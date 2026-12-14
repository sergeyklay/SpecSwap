# Builds the changelog CurseForge shows for one file from CHANGES.txt: only
# the tagged version, so the app's Installed version and Latest version tabs
# each show what that version changed. Fails when the version has no notes.
#
# Usage: awk -v version=1.2.0 -f .github/release-notes.awk CHANGES.txt

/^[^-[:space:]]/ {
    inTagged = (index($0, version " (") == 1)
    if (inTagged) {
        print "# SpecSwap: Forever"
        print ""
        print "## " $0
        found = 1
    }
    next
}

inTagged {
    sub(/ \(#[0-9]+\)$/, "")
    if ($0 ~ /^- /) {
        notes++
    }
    print
}

END {
    if (!found || notes == 0) {
        print "CHANGES.txt has no release notes under " version > "/dev/stderr"
        exit 1
    }
}
