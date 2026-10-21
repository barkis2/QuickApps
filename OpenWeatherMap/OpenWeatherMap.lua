--[[============================================================================
    OpenWeatherMap QuickApp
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

    This QuickApp is based on the com.fibaro.weather base class.

    Configuration:
    * Create a QuickApp Variable named APIKey and enter your OpenWeatherMap API key.
  
    Application:
    * This QuickApp may be used as the default weather app for your hub by
      selecting it as the Weather provider on the Devices->Main Devices tab
      in the hub's web interface.
--]]

function QuickApp:setWxCondition(condition)
    local conditionsMap = {
        Clear = "clear",
        Clouds = "cloudy",
        Thunderstorm = "storm",
        Squall = "storm",
        Tornado = "storm",
        Extreme = "storm",
        Snow = "snow",
        Rain = "rain",
        Drizzle = "rain",
        Mist = "fog",
        Smoke = "fog",
        Haze = "fog",
        Dust = "fog",
        Fog = "fog",
        Sand = "fog",
        Ash = "fog"
    }

    local conditionCodes = {
        unknown = 3200,
        clear = 32,
        rain = 40,
        snow = 38,
        storm = 666,
        cloudy = 30,
        fog = 20
    }

    local hubCondition = conditionsMap[condition] or "unknown"
    local conditionCode = conditionCodes[hubCondition]

    self:debug(
        string.format(
            "Updating condition: OpenWeather=%s, hub=%s, code=%d",
            tostring(condition),
            hubCondition,
            conditionCode
        )
    )

    self:updateProperty("ConditionCode", conditionCode)
    self:updateProperty("WeatherCondition", hubCondition)
end

function QuickApp:fetchWeatherData()
    local URL =string.format(
        "https://api.openweathermap.org/data/2.5/weather?lat=%.8f&lon=%.8f&units=metric&appid=%s",
        self.lat,
        self.lon,
        self.key
    )

    self:debug(string.format("Fetching weather: lat=%.8f, lon=%.8f", self.lat, self.lon))

    self.http:request(
        URL,
        {
            options = {
                method = "GET"
            },
            success = function(response)
                local ok, data = pcall(json.decode, response.data or "")

                if not ok or type(data) ~= "table" then
                    self:error("Unable to decode OpenWeather response")
                    self:scheduleNext()
                    return
                end

                local status = tonumber(response.status)
                local apiCode = tonumber(data.cod)

                if (status and status ~= 200) or (apiCode and apiCode ~= 200) then
                    self:error(
                        string.format(
                            "OpenWeather request failed: HTTP=%s, API=%s, message=%s",
                            tostring(status),
                            tostring(data.cod),
                            tostring(data.message)
                        )
                    )
                    self:scheduleNext()
                    return
                end

                self:onWeatherDataReceived(data)
                self:scheduleNext()
            end,
            error = function(err)
                self:error("OpenWeather HTTP error: " .. json.encode(err))
                self:scheduleNext()
            end
        }
    )
end

function QuickApp:onWeatherDataReceived(data)
    self:debug("OpenWeatherMap data received")

    -- handle temperature
    -- OpenWeatherMap supplies temperature in requested units (metric or imperial)
    -- Base class com.fibaro.weather expects metric values,
    -- i.e., temperature in Celsius, however (but undocumented & not supported)
    -- will alternately accept Fahrenheit when unit type is passed.
    -- Conversion to local weather units is handled by the base class.
    if data.main and data.main.temp then
        local temperature = tonumber(data.main.temp)
        if temperature then self:updateProperty("Temperature", temperature) end
        self:debug(string.format("Temperature: %s C", tostring(data.main.temp)))
        self:debug(string.format("Temperature: %s F", (temperature * 9/5) + 32))
    end

    if data.main and data.main.humidity then
        local humidity = tonumber(data.main.humidity)
        if humidity then self:updateProperty("Humidity", data.main.humidity) end
    end

    -- handle wind speed
    -- OpenWeatherMap supplies wind speed in requested units (metric or imperial)
    -- Base class com.fibaro.weather expects metric values,
    -- i.e., speed in kph (kilometres per hour).
    -- Conversion to local weather units is handled by the base class.
    if data.wind and data.wind.speed then
        local windSpeed = tonumber(data.wind.speed)
        if windSpeed then self:updateProperty("Wind", windSpeed) end
        self:debug(string.format("Wind speed: %s km/h", tostring(data.wind.speed)))
        self:debug(string.format("Wind speed: %s mph", tostring(windSpeed / 1.609344)))
    end

    -- handle current conditions
    if data.weather and data.weather[1] and data.weather[1].main then
        self:setWxCondition(data.weather[1].main)
    else
        self:setWxCondition(nil)
    end
end

function QuickApp:scheduleNext()
    if self.pollTimer then
        clearTimeout(self.pollTimer)
        self.pollTimer = nil
    end

    -- we poll the weather provider every 15 minutes
    self.pollTimer =
        fibaro.setTimeout(15 * 60 * 1000,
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

    self.key = tostring(self:getVariable("APIKey") or ""):match("^%s*(.-)%s*$")
    if type(self.key) ~= "string" or self.key == "" then
        self:error("Missing required QuickApp variable: APIKey")
        return
    end

    self.http = net.HTTPClient({timeout = 10000})
    self:fetchWeatherData()
end
