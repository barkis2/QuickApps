--[[============================================================================
    Solar Noon QuickApp
    ============================================================================
    Version 2.0 - 08/08/2026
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

    This QuickApp is based on the hub's Generic device type.

    Configuration:
    * Create a Custom Event named "eSolarNoon"
    * A Quick App variable named "MinutesOffset" will be created at startup & set
      to zero if not present and may be adjusted by the user (see below).
  
   Usage:
    * When the "Update" button is pressed, the QuickApp calls the sunrisesunset.io API
      to look up the local time of Solar Noon for your latitude & longitude. Use a
      Block Scene to press the "Update" button sometime after midnight when things
      probably aren't too busy--a good time to do this might be in a Block Scene
      that runs at dawn (and may do other housekeeping chores, too) and avoids issues
      with transition to/from Daylight Savings Time.
    * If Solar Noon is in the future, the QuickApp will wait until then. It emits an
      event (eSolarNoon) to signal any listening Scene to perform actions when
      Solar Noon occurs. If Solar Noon is in the past, nothing happens. Another
      scene may trigger on the event--perhaps checking other conditions,
      as well, such as Home/Away--to cause automations to occur each day at Solar Noon.
    * The user may optionally set an offset (in minutes) to be applied to Solar Noon
      the next time it is retrieved by adjusting the slider control.
    
    Application:
      A typical usage of Solar Noon is to trigger automated window shades to close when
      the afternoon sun shines on westerly-facing windows or to open those shades after
      the morning has passed for easterly-facing windows.

      Adjustment of any needed offset to Solar Noon may be done periodically by a
      scene to account for variations due to other factors. For example, when sunlight
      passes through a window shaded by an overhang, external structures, or because of
      seasonal variations to the angle of the sun relative to the window.
--]]

local http = net.HTTPClient()

-- QuickApp initial method called after each save or on gateway startup.
function QuickApp:onInit()
    self:debug("onInit")
    self:updateView("label_ID_0", "text", "Solar Noon: Unknown")

    -- get our latitude & longitude
    -- note: location 0,0 is valid, but nobody lives there!
    local location = api.get("/settings/location") or {}
    self.lat = tonumber(location.latitude) or 0
    self.lon = tonumber(location.longitude) or 0
    self:debug(string.format("Location is : %.8f, %.8f", self.lat, self.lon))

    -- see if the user set a valid numeric offset & initialize it if needed
    local offset = tonumber(self:getVariable("MinutesOffset")) or 0
    offset = math.max(-20, math.min(20, offset))
    self:setVariable("MinutesOffset", tostring(offset))

    -- set up offset slider control
    self:updateView("Offset", "text", "Offset (Minutes)")
    self:updateView("Offset", "min", "-20")                 -- set min/max values
    self:updateView("Offset", "max", "20")
    self:updateView("Offset", "value", tostring(offset))    -- init slider position

    self:fetchAndScheduleSolarNoon()
end

-- Cancel previous timer, if any
function QuickApp:cancelSolarNoonTimer()
    if self.solarNoonTimer then
        hub.clearTimeout(self.solarNoonTimer)
        self.solarNoonTimer = nil
        self:debug("Cancelled previous solar-noon timer.")
    end
end

-- get Solar Noon and Schedule Event
function QuickApp:fetchAndScheduleSolarNoon()
    -- utility to convert time string (like "12:45:01 PM") to seconds
    local function timeStringToEpoch(timestr, dateTable)
        local hour, min, sec, ampm = timestr:match("^(%d%d?):(%d%d):(%d%d)%s*([AP]M)$")
        if not hour then
            self:error("Unexpected solar_noon format: " .. tostring(timestr))
            return nil
        end
        hour = tonumber(hour); min = tonumber(min); sec = tonumber(sec)
        if ampm == "AM" then
            if hour == 12 then hour = 0 end
        elseif ampm == "PM" then
            if hour < 12 then hour = hour + 12 end
        else
            return nil
        end
        dateTable = dateTable or os.date("*t") -- default to today
        dateTable.hour = hour
        dateTable.min = min
        dateTable.sec = 0           -- trigger at the start of the reported minute
        return os.time(dateTable)
    end

    -- get time of today's Solar Noon using Z-Box location
    local req = string.format(
            "https://api.sunrisesunset.io/json?lat=%.6f&lng=%.6f&date=%s",
            self.lat, self.lon, os.date("%Y-%m-%d")
        )
        http:request(req, {
        options = {
            method = "GET",
            headers = {["Accept"] = "application/json"}
        },
        success = function(response)
            local ok,resp = pcall(json.decode, response.data)
            if not ok or type(resp) ~= "table"
                    or type(resp.results) ~= "table"
                    or type(resp.results.solar_noon) ~= "string" then
                self:error("Invalid SunriseSunset.io response: " .. tostring(response.data))
                self:updateView("label_ID_0", "text", "Solar Noon: API error")
                return
            end

            -- get Solar Noon in seconds
            local timeSolarNoon = timeStringToEpoch(resp.results.solar_noon)
            if not timeSolarNoon then
                self:updateView("label_ID_0", "text", "Solar Noon: Parse error")
                return
            end
            self:debug("Solar Noon: "..timeSolarNoon)

            -- convert offset (if any) from minutes to seconds
            local offset = tonumber(self:getVariable("MinutesOffset")) or 0
            timeSolarNoon = timeSolarNoon + (offset * 60)
            self:debug("Offset Solar Noon: "..timeSolarNoon)

            -- set a callback at solar noon later today,
            -- then emit event 'eSolarNoon'
           	local timeout = timeSolarNoon - os.time()
            if timeout >= 0 then
                self:cancelSolarNoonTimer()

                local scheduledText = os.date("%I:%M %p", timeSolarNoon)
                self:updateView("label_ID_0", "text", "Solar Noon: " .. scheduledText)

                self:debug(string.format("Scheduling eSolarNoon in %.1f minutes.",
                    timeout / 60
                ))

                self.solarNoonTimer = hub.setTimeout(timeout * 1000, function()
                    self.solarNoonTimer = nil
                    self:debug("Emitting eSolarNoon")
                    hub.emitCustomEvent("eSolarNoon")
                end)
            else
                self:updateView("label_ID_0", "text", "Solar Noon is in the past.")
            end
        end,
        error = function(err)
            self:error("HTTP request failed: " .. tostring(err))
            self:updateView("label_ID_0", "text", "Solar Noon: API error")
        end
        }
    )
end

-- Handle QuickApp 'Offset' Slider
function QuickApp:onSliderChanged(args)
    local val = tonumber(args.values[1]) or 0
    val = math.max(-20, math.min(20, val))

    self:setVariable("MinutesOffset", tostring(val))
    self:updateView("Offset", "value", tostring(val))
    self:debug("MinutesOffset changed to " .. tostring(val))
end

-- Handle QuickApp 'Update' Button
function QuickApp:onUpdateReleased()
    self:fetchAndScheduleSolarNoon()
end
