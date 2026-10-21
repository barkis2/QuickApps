--[[============================================================================
    WeatherAPI.com QuickApp
    ============================================================================
    Version 2.0 - 10/21/2026
    Copyright (c) 2026 John Cole
    Released under the MIT License (see below)

    * Permission is hereby granted, free of charge, to any person obtaining a copy
      of this software and associated documentation files (the "Software"), to deal
      in the Software without restriction, including without limitation the rights
      to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
      copies of the Software, and to permit persons to whom the Software is
      furnished to do so, subject to the following conditions: The above copyright
      notice and this permission notice shall be included in all copies or
      substantial portions of the Software.

    * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
      IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
      FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
      AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
      LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
      OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
      THE SOFTWARE.

    This QuickApp is based on the com.fibaro.weather base class and uses
    the API provided by WeatherAPI (https://www.weatherapi.com/). You must
    create an account and obtain an API Key prior to usage.

    Configuration:
    * Create a QuickApp Variable named APIKey and enter your WeatherAPI.com API key.
    * Optionally, create a QuickApp variable named pollMinutes and enter tie
      desired polling interval, in minutes. Do not exceed the maximum calls per day
      you are allowed for your account.

    Application:
    * This QuickApp may be used as the default weather app for your hub by
      selecting it as the Weather provider on the Devices->Main Devices tab
      in the hub's web interface.
--]]

function QuickApp:setWxCondition(condition)
    local conditionCodes = {
        unknown = 3200,
        clear = 32,
        rain = 40,
        snow = 38,
        storm = 666,
        cloudy = 30,
        fog = 20
    }

    local conditionCode = conditionCodes[condition] or conditionCodes.unknown
    self:debug(
        string.format("Updating condition: condition=%s, code=%d",
            tostring(condition),
            conditionCode
        )
    )

    self:updateProperty("ConditionCode", conditionCode)
    self:updateProperty("WeatherCondition", condition)
end

function QuickApp:setWeatherApiCondition(conditionCode, conditionText)
    local code = tonumber(conditionCode)
    local text = tostring(conditionText or ""):lower()
    local condition = "unknown"

    -- Clear / sunny
    if code == 1000 then
        condition = "clear"

    -- Partly cloudy, cloudy, overcast
    elseif code == 1003 or code == 1006 or code == 1009 then
        condition = "cloudy"

    -- Mist, fog, freezing fog, and poor-visibility atmospheric conditions
    elseif code == 1030 or code == 1135 or code == 1147
        or text:find("mist", 1, true)
        or text:find("fog", 1, true)
        or text:find("haze", 1, true)
        or text:find("smoke", 1, true)
        or text:find("dust", 1, true)
        or text:find("sand", 1, true)
        or text:find("ash", 1, true) then
        condition = "fog"

    -- Thunderstorm, including rain/snow with thunder
    elseif code == 1087
        or (code and code >= 1273 and code <= 1282)
        or text:find("thunder", 1, true)
        or text:find("tornado", 1, true)
        or text:find("squall", 1, true) then
        condition = "storm"

    -- Snow, sleet, ice pellets, blizzard, and freezing precipitation
    elseif (code and code >= 1066 and code <= 1072)
        or (code and code >= 1114 and code <= 1117)
        or (code and code >= 1204 and code <= 1237)
        or (code and code >= 1249 and code <= 1264)
        or text:find("snow", 1, true)
        or text:find("sleet", 1, true)
        or text:find("blizzard", 1, true)
        or text:find("ice", 1, true) then
        condition = "snow"

    -- Rain, drizzle, showers, and freezing rain
    elseif (code and code >= 1063 and code <= 1069)
        or (code and code >= 1150 and code <= 1201)
        or (code and code >= 1240 and code <= 1248)
        or text:find("rain", 1, true)
        or text:find("drizzle", 1, true)
        or text:find("shower", 1, true) then
        condition = "rain"
    end

    self:debug(
        string.format("WeatherAPI condition: code=%s, text=%s, mapped=%s",
            tostring(conditionCode),
            tostring(conditionText),
            condition
        )
    )

    self:setWxCondition(condition)
end

function QuickApp:fetchWeatherData()
    local URL = string.format("https://api.weatherapi.com/v1/current.json?key=%s&q=%.8f,%.8f&aqi=no",
        self.ApiKey,
        self.lat,
        self.lon)

    self:debug(
        string.format("Fetching WeatherAPI data: lat=%.8f, lon=%.8f",
            self.lat,
            self.lon
        )
    )

    self.http:request(
        URL,
        {
            options = {
                method = "GET"
            },

            success = function(response)
                local ok, data = pcall(json.decode, response.data or "")

                if not ok or type(data) ~= "table" then
                    self:error("Unable to decode WeatherAPI response")
                    self:scheduleNext()
                    return
                end

                local status = tonumber(response.status)

                if (status and status ~= 200) or data.error then
                    local apiError = data.error or {}

                    self:error(
                        string.format("WeatherAPI request failed: HTTP=%s, API=%s, message=%s",
                            tostring(status),
                            tostring(apiError.code),
                            tostring(apiError.message)
                        )
                    )

                    self:scheduleNext()
                    return
                end

                self:onWeatherDataReceived(data)
                self:scheduleNext()
            end,

            error = function(err)
                self:error("WeatherAPI HTTP error: " .. json.encode(err))
                self:scheduleNext()
            end
        }
    )
end

function QuickApp:onWeatherDataReceived(data)
    self:debug("WeatherAPI data received")

    local current = data.current
    if type(current) ~= "table" then
        self:error("WeatherAPI response does not contain current weather data")
        return
    end

    -- handle temperature
    -- WeatherAPI supplies metric temperature in Celsius & imperial temperature
    -- in Fahrenheit. Base class com.fibaro.weather expects metric values,
    -- i.e., temperature in Celsius. Hopwever (but undocumented & not supported)
    -- will alternately accept Fahrenheit when unit type is passed.
    -- Conversion to local weather units is handled by the base class.
    local temperature = tonumber(current.temp_c)
    if temperature then self:updateProperty("Temperature", temperature) end
    self:debug(string.format("Temperature: %s %s", tostring(current.temp_c), "C"))
    self:debug(string.format("Temperature: %s %s", tostring(current.temp_f), "F"))

    -- handle humidity
    local humidity = tonumber(current.humidity)
    if humidity then self:updateProperty("Humidity", humidity) end
    self:debug(string.format("Humidity: %s %%", tostring(current.humidity)))

    -- handle wind speed
    -- WeatherAPI supplies metric wind in kph & imperial wind in mph
    -- base class com.fibaro.weather expects metric values,
    -- i.e., speed in kph (kilometres per hour). However, will not accept
    -- imperial (mph) even when passing unit type.
    -- Conversion to local weather units is handled by the base class.
    self:debug(string.format("Wind speed: %s %s", tostring(current.wind_kph), "kph"))
    self:debug(string.format("Wind speed: %s %s", tostring(current.wind_mph), "mph"))

    local windSpeed = tonumber(current.wind_kph)
    if windSpeed then
        self:updateProperty("Wind", windSpeed)
    end

    -- handle current conditions
    if current.condition then
        self:setWeatherApiCondition(current.condition.code, current.condition.text)
    else
        self:setWxCondition("unknown")
    end
end

function QuickApp:scheduleNext()
    if self.pollTimer then
        clearTimeout(self.pollTimer)
        self.pollTimer = nil
    end

    -- we poll the weather provider every 15 minutes (by default)
    self.pollTimer = fibaro.setTimeout(self.pollInterval * 60 * 1000,
        function()
            self.pollTimer = nil
            self:fetchWeatherData()
        end
    )
end

function QuickApp:onInit()
    self:debug("onInit")

    local dev = api.get("/devices/" .. plugin.mainDeviceId) or {}
    if not dev.enabled then
        self:debug("QuickApp disabled")
        return
    end

    local location = api.get("/settings/location") or {}
    self.lat = tonumber(location.latitude)
    self.lon = tonumber(location.longitude)
    if not self.lat or not self.lon then
        self:error("Hub location is not configured with valid latitude and longitude")
        return
    end

    self.ApiKey = tostring(self:getVariable("APIKey") or ""):match("^%s*(.-)%s*$")
    if self.ApiKey == "" then
        self:error("Missing required QuickApp variable: APIKey")
        return
    end

    self.pollInterval = tonumber(self:getVariable("pollMinutes")) or 15

    self.http = net.HTTPClient({timeout = 10000})
    self:fetchWeatherData()
end
