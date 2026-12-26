@echo off
rem Like "pmux ls", plus each session's note. Without a note it needs plain spaces: padding an empty @note prints "@note".
psmux ls -F "#{session_name}: #{?@note,#{p28:@note},                            } #{session_windows} windows (created #{t:session_created})#{?session_attached, (attached),}"
