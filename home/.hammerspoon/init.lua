-- ~/.hammerspoon/init.lua

hs.allowAppleScript(true)

-- Match the rice: barik pill widgets (rounded corners, semibold white text)
-- with the JankyBorders accent (0xffcad3f5) as the outline.
hs.alert.defaultStyle.fillColor = { white = 0, alpha = 0.6 }
hs.alert.defaultStyle.strokeColor = { hex = "#cad3f5", alpha = 1 }
hs.alert.defaultStyle.strokeWidth = 2
hs.alert.defaultStyle.radius = 12
hs.alert.defaultStyle.textColor = { white = 1, alpha = 0.9 }
hs.alert.defaultStyle.textFont = "SF Pro Text Semibold"
hs.alert.defaultStyle.textSize = 22
hs.alert.defaultStyle.padding = 22
hs.alert.defaultStyle.fadeInDuration = 0.1
hs.alert.defaultStyle.fadeOutDuration = 0.15

local statusAlertId = nil

local function showStatusAlert(text, duration)
  if statusAlertId then
    hs.alert.closeSpecific(statusAlertId, 0)
    statusAlertId = nil
  end
  statusAlertId = hs.alert.show(text, duration or math.huge)
end

hs.urlevent.bind("riftreload", function()
  showStatusAlert("Rift config reloaded", 2)
  hs.notify.new({
    title = "Hammerspoon",
    informativeText = "Rift config reloaded",
  }):send()
end)

local function closeStatusAlert()
  if statusAlertId then
    hs.alert.closeSpecific(statusAlertId, 0)
    statusAlertId = nil
  end
end

hs.urlevent.bind("musicmodeon", function()
  showStatusAlert("Audio Control")
end)

hs.urlevent.bind("musicmodeoff", function()
  closeStatusAlert()
end)

hs.urlevent.bind("hudmodeon", function()
  showStatusAlert("Brightness Control")
end)

hs.urlevent.bind("hudmodeoff", function()
  closeStatusAlert()
end)

hs.urlevent.bind("vimmodeon", function()
  showStatusAlert("Global Vim Motions")
end)

hs.urlevent.bind("vimmodeoff", function()
  closeStatusAlert()
end)

hs.urlevent.bind("amphetaminetoggle", function()
  local _, isActive = hs.osascript.applescript(
    'tell application "Amphetamine" to session is active'
  )

  if isActive then
    hs.osascript.applescript('tell application "Amphetamine" to end session')
    showStatusAlert("Amphetamine: Off", 1.5)
  else
    hs.osascript.applescript(
      'tell application "Amphetamine" to start new session with options {duration:0, interval:0, displaySleepAllowed:false}'
    )
    showStatusAlert("Amphetamine: On", 1.5)
  end
end)

hs.urlevent.bind("nightshifttoggle", function()
  local nightlight = "/opt/homebrew/bin/nightlight"
  hs.execute(nightlight .. " toggle")
  local status = hs.execute(nightlight .. " status"):gsub("%s+", "")

  if status == "on" then
    showStatusAlert("Night Shift: On", 1.5)
  else
    showStatusAlert("Night Shift: Off", 1.5)
  end
end)
