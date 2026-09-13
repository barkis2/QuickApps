--[[============================================================================
    Bond Bridge Controller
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

    This QuickApp is based on the Base Shutter Type Without Positioning.

    Configuration:
    * Fill in the two tables, below:
      tBlinds - populate with window blind or group IDs, using the ID for
      each device or group as shown in the Bond app. Fill in the 'type' field
      with either 'devices' or 'groups.' The 'label' field takes your preferred
      label text shown in the QuickApp user interface.
      tScenes - populated simalarly with the ID of each scene shown in the
      Bond app and your preferred label text.
    * Enter your Bond hub IP address in the Bond_IP QuickApp variable. You
      may find the address by examining the Bond Bridge configuration in the
      Bond app (it is found by tapping on the bridge in the app, tapping
      Advanced Settings, then Network Info). IMPORTANT: it is reccommended to
      reserve this address in your router settings or configure the bridge
      to use a Static IP address by utilizing the options under Advanced Network
      Settings in the Bond app to guard against a changing IP address being
      assigned to your bridge device.
    * Copy your bridge's Local Token as shown in the Bond app into the
      Bond_TOKEN QuickApp variable.
  
   Usage:
    * Blinds:
      Any window blind or blinds that can be paired with the Bond Bridge
      can be controlled individually with this QuickApp.
    * Groups:
      A number of blinds configured in a 'group' using the Bond app can be
      controlled as if they were a single bline.
    * Scenes:
      Anything you can set up in the Bond Bridge app to be controlled via a
      scene can be controlled with this Quickapp. For example, you can control
      supported devices such as a ceiling fan, your fireplace, or control an outlet
      paired with the bridge.
    
    Application:
      A typical usage of this QuickApp is to adjust automated window shades connected
      using the Bond Bridge from Z-Box scene(s).
      Note: this Quickapp has only been tested with the Bond model BD-1000 bridge,
      but it should work with other Bond products that use the same published API.
--]]

--
-- BEGIN CONFIGURATIOH OPTIONS ------------------------------------------

-- Configured Window Blinds/Groups
local tBlinds = {
    {id="1857ba8d303ae9b7",type="devices",name="Kitchen Window Shade"},
    {id="cf6e1c054c19942b",type="devices",name="Master Transom Shade"},
    {id="65026f1e919a7eed",type="devices",name="Master Bath Shade"},
    {id="afe67dd0a78d2e3b",type="devices",name="Guest Transom Shade"},
    {id="449b1916e8b2d260",type="groups",name="Master Bedroom Shades"},
    --{id="",type="",name=""},
}
local numBlinds = 0         -- DO NOT MODIFY
local selectedBlind = 1     -- DO NOT MODIFY

-- Configured Scenes
local tScenes = {
    {id="9d193702521301b7",name="Open All Shades"},
    {id="77e35c312357b8fd",name="Open Kitchen Shade"},
    {id="07a3d7035620e846",name="Open Master Bedroom Shades"},
    {id="38c8bcdf8f7cf474",name="Close All Shades"},
    {id="8483ecff693a0e6d",name="Close Fixed Shades"},
    {id="5588e011daaba25e",name="Close Kitchen Shade"},
    {id="32c60e1205c948fc",name="Close Master Bedroom Shades"}
    --{id="",name=""},
}
local numScenes = 0         -- DO NOT MODIFY
local selectedScene = 1     -- DO NOT MODIFY

-- END CONFIGURATIOH OPTIONS --------------------------------------------
--

local function isValidIndex(t, idx)
    return type(idx) == "number" and idx >= 1 and idx <= #t
end

-- Base shutter type must handle actions: open, close, stop
-- Base shutter supports "state" property with possible values: Opening, Opened, Closing, Closed

function QuickApp:open()
    if not isValidIndex(tBlinds, selectedBlind) then
        self:debug("No valid blind selected")
        return
    end

    self:debug("Opening " .. tostring(selectedBlind))
    self:updateProperty("state", "Opening")
    self:executeBondBridgeBlind(tBlinds[selectedBlind].id, tBlinds[selectedBlind].type, "Open")
    self:updateProperty("state", "Opened")
end

function QuickApp:close()
    if not isValidIndex(tBlinds, selectedBlind) then
        self:debug("No valid blind selected")
        return
    end

    self:debug("Closing " .. tostring(selectedBlind))
    self:updateProperty("state", "Closing")
    self:executeBondBridgeBlind(tBlinds[selectedBlind].id, tBlinds[selectedBlind].type, "Close")
    self:updateProperty("state", "Closed")
end

function QuickApp:stop()
    if not isValidIndex(tBlinds, selectedBlind) then
        self:debug("No valid blind selected")
        return
    end

    self:debug("Stopping " .. tostring(selectedBlind))
    self:executeBondBridgeBlind(tBlinds[selectedBlind].id, tBlinds[selectedBlind].type, "Hold")
    self:updateProperty("state", "unknown")
end

-- handle blind selection
function QuickApp:onBlindSliderChanged(args)
    local val = tonumber(args and args.values and args.values[1])
    if not isValidIndex(tBlinds, val) then
        self:debug("Invalid blind slider value: " .. tostring(val))
        return
    end

    selectedBlind = val
    self:debug("Blind Slider index = "..tostring(val))
    self:updateView("Blind_Select", "value", tostring(val)) -- update position
    self:updateView("label_ID_5", "text", tostring(tBlinds[val]["name"]))
    self:updateProperty("state", "unknown")                 -- blind icon middle
end

-- handle scene selection
function QuickApp:onSceneSliderChanged(args)
    local val = tonumber(args and args.values and args.values[1])
    if not isValidIndex(tScenes, val) then
        self:debug("Invalid scene slider value: " .. tostring(val))
        return
    end

    selectedScene = val
    self:debug("Scene Slider index = "..tostring(val))
    self:updateView("Scene_Select", "value", tostring(val)) -- update position
    self:updateView("label_ID_5_1", "text", tScenes[val].name)
end

-- handle run scene button
function QuickApp:onSceneRunBtn()
    if not isValidIndex(tScenes, selectedScene) then
        self:debug("No valid scene selected")
        return
    end

    self:debug("Running scene " .. tostring(selectedScene))
    self:executeBondBridgeScene(tScenes[selectedScene].id)
end

-- look for Bond Bridge on Network
function QuickApp:getBondBridgeInfo()
    local ip = self:getVariable("Bond_IP")
    if not ip or ip == "" then
        self:updateView("label_ID_0", "text", "Bond_IP not set")
        self.bridgeFound = false
        return
    end

    local req = "http://" .. ip .. "/v2/sys/version"
    self.httpClient:request(req, {
        options = {
            method = "GET",
            headers = { ["Content-Type"] = "application/json" }
        },
        success = function(response)
            local ok, resp = pcall(json.decode, response.data)
            if ok and resp and resp.fw_ver then
                self:updateView("label_ID_0", "text", "Bond Bridge found at " .. ip .. " - Version " .. tostring(resp.fw_ver))
                self.bridgeFound = true
            else
                self:updateView("label_ID_0", "text", "Bond Bridge found at " .. ip .. " - version unknown")
                self.bridgeFound = true
            end
        end,
        error = function(err)
            self:debug("HTTP request failed: " .. tostring(err))
            self:updateView("label_ID_0", "text", "Bond Bridge NOT found at " .. ip)
            self.bridgeFound = false
        end
    })
end

-- Execute a Bond Bridge Scene
function QuickApp:executeBondBridgeScene(sceneID)
    if self.bridgeFound ~= true then return end

    local ip = self:getVariable("Bond_IP")
    local token = self:getVariable("Bond_TOKEN")
    if not ip or ip == "" or not token or token == "" then
        self:debug("Missing Bond_IP or Bond_TOKEN for scene")
        return
    end

    local req = "http://" .. ip .. "/v2/scenes/" .. tostring(sceneID) .. "/run"
    self:debug("Request: " .. req)

   	local requestBody = {
		action = "create",
		params = {
			type = "local",
			description = ""
		}
	}

    self.httpClient:request(req, {
        options = {
            data = json.encode(requestBody),
            method = "PUT",
            headers = {
                ["Content-Type"] = "application/json",
                ["BOND-Token"] = token
            }
        },
        success = function()
            self:debug("Scene run succeeded")
        end,
        error = function(err)
            self:debug("Scene run failed: " .. tostring(err))
        end
    })
end

-- Execute a Bond Bridge Blind Action
function QuickApp:executeBondBridgeBlind(blindID, type, action)
    if self.bridgeFound ~= true then return end

    local ip = self:getVariable("Bond_IP")
    local token = self:getVariable("Bond_TOKEN")
    if not ip or ip == "" or not token or token == "" then
        self:debug("Missing Bond_IP or Bond_TOKEN for blind action")
        return
    end

    local req = "http://" .. ip .. "/v2/" .. type .."/" .. tostring(blindID) .. "/actions/" .. tostring(action)
    self:debug("Request: " .. req)

   	local requestBody = {
		action = "create",
		params = {
			type = "local",
			description = ""
		}
	}

    self.httpClient:request(req, {
        options = {
            data = json.encode(requestBody),
            method = "PUT",
            headers = {
                ["Content-Type"] = "application/json",
                ["BOND-Token"] = token
            }
        },
        success = function()
            self:debug("Blind action succeeded: " .. tostring(action))
        end,
        error = function(err)
            self:debug("Blind action failed: " .. tostring(err))
        end
    })
end

-- This is QuickApp inital method, called right after
-- the QuickApp starts (after each save or on gateway startup). 

function QuickApp:onInit()
    self:debug("onInit")
    self.httpClient = net.HTTPClient({ timeout = 5000 })

    local dev = api.get("/devices/" .. (id or plugin.mainDeviceId))
    local isEnabled = (dev or {}).enabled == true
    self:debug("QuickApp enabled for id " .. tostring(plugin.mainDeviceId) .. ": " .. tostring(isEnabled))

    self.bridgeFound = false

    if not isEnabled then
        self:debug("QuickApp DISABLED")
        self:updateView("label_ID_0", "text", "Bond Bridge QuickApp DISABLED")
        return
    end

    --self:debug("Blinds configured:")
    numBlinds = 0
    for i, v in ipairs(tBlinds) do
        if v.id and v.name then
            --self:debug(i .. ": " .. v.id .. " " .. v.name)
            numBlinds = numBlinds + 1
        end
    end

    if numBlinds > 0 then
        self:updateView("Blind_Select", "text", "Select Blind...")
        self:updateView("Blind_Select", "visible", "true")
        self:updateView("Blind_Select", "min", "1")
        self:updateView("Blind_Select", "max", tostring(numBlinds))
        self:updateView("Blind_Select", "value", "1")
        self:updateView("label_ID_5", "text", tBlinds[1].name)
        selectedBlind = 1
    else
        self:debug("No Blinds configured")
        self:updateView("label_ID_5", "text", "No Blinds Available")
    end

    self:updateProperty("state", "unknown")

    --self:debug("Scenes configured:")
    numScenes = 0
    for i, v in ipairs(tScenes) do
        if v.id and v.name then
            --self:debug(i .. ": " .. v.id .. " " .. v.name)
            numScenes = numScenes + 1
        end
    end

    if numScenes > 0 then
        self:updateView("Scene_Select", "text", "Select Scene...")
        self:updateView("Scene_Select", "visible", "true")
        self:updateView("Scene_Select", "min", "1")
        self:updateView("Scene_Select", "max", tostring(numScenes))
        self:updateView("Scene_Select", "value", "1")
        self:updateView("label_ID_5_1", "text", tScenes[1].name)
        selectedScene = 1
    else
        self:updateView("label_ID_5_1", "text", "No Scenes Available")
        self:debug("No Scenes configured")
 end

    self:getBondBridgeInfo()
end