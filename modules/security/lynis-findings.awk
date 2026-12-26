# Lynis rewrites the report during an audit. Only display a completed run.
BEGIN { FS = "[|]" }
/^report_datetime_end=/ { sub(/^[^=]*=/, ""); date = $0 }
/^lynis_tests_done=/ { sub(/^[^=]*=/, ""); tests = $0 }
/^finish=true$/ { complete = 1 }
/^(warning|suggestion)\[\]=/ {
    gsub(/[[:cntrl:]]/, " ")
    split($1, key, "=")
    finding = "  " key[2] "  " $2
    if (key[1] == "warning[]") warnings[++w] = finding
    else suggestions[++s] = finding
}
END {
    if (!complete || !date || !tests) {
        print "Incomplete report. Wait for Lynis to finish or run a new audit."
        exit 1
    }
    printf "Lynis · %s · %d checks\n\nWarnings (%d)\n", date, tests, w
    for (i = 1; i <= w; i++) print warnings[i]
    printf "\nSuggestions (%d)\n", s
    for (i = 1; i <= s; i++) print suggestions[i]
}
