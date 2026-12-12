# Builds the changelog players see on CurseForge from CHANGELOG.md: the
# tagged release and every older one, with plain version headings and
# without pull request links. Fails when the tagged release has no notes.
#
# Usage: awk -v version=1.2.0 -f .github/release-notes.awk CHANGELOG.md

/^## \[/ {
    if (index($0, "## [" version "]") == 1) {
        started = 1
        inTagged = 1
    } else {
        inTagged = 0
    }
    if (started) {
        # "## [1.2.0] - 2026-12-12" becomes "## 1.2.0 (2026-12-12)"
        split(substr($0, 5), parts, /\] - /)
        print "## " parts[1] (parts[2] != "" ? " (" parts[2] ")" : "")
    }
    next
}

/^\[[^]]+\]: / { next }

started {
    sub(/ \(\[#[0-9]+\]\([^)]*\)\)$/, "")
    if (inTagged && $0 ~ /[^[:space:]]/) {
        taggedLines++
    }
    print
}

END {
    if (!started || taggedLines == 0) {
        print "CHANGELOG.md has no release notes under ## [" version "]" > "/dev/stderr"
        exit 1
    }
}
