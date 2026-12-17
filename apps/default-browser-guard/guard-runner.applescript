-- Thin stay-open runner. Holds the Accessibility permission; logic lives in guard-check.scpt.
property checker : missing value
property lastErr : ""

on run
	set checker to load script (POSIX file ((POSIX path of (path to home folder)) & "Library/Application Support/DefaultBrowserGuard/guard-check.scpt"))
	logLine("started")
end run

on idle
	try
		checker's check()
	on error msg number num
		if msg is not lastErr then logLine("error " & num & ": " & msg)
		set lastErr to msg
	end try
	return 0.5
end idle

on logLine(t)
	do shell script "echo \"$(date '+%F %T') " & t & "\" >> ~/Library/Logs/DefaultBrowserGuard.log"
end logLine
