-- Auto-answers macOS's "change your default web browser?" dialog with "Keep <current default>"
-- whenever the browser asking is any Chrome/Chromium build. Other browsers are left alone.
-- Edit, then run build.sh and: launchctl kickstart -k gui/$(id -u)/com.user.default-browser-guard
on check()
	tell application "System Events"
		if not (exists process "CoreServicesUIAgent") then return
		tell process "CoreServicesUIAgent"
			repeat with w in windows
				-- a window can vanish mid-loop once an earlier one is answered; skip it
				try
					set keepBtn to missing value
					set fromChrome to false
					repeat with b in buttons of w
						set n to name of b
						if n starts with "Keep" then set keepBtn to b
						if n starts with "Use" and (n contains "Chrome" or n contains "Chromium") then set fromChrome to true
					end repeat
					if fromChrome and keepBtn is not missing value then click keepBtn
				end try
			end repeat
		end tell
	end tell
end check
