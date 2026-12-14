# Prints one version's notes from CHANGES.txt. For CurseForge, the default,
# they carry a title and version heading and lose pull request references,
# so the app's Installed version and Latest version tabs each show what that
# version changed. With target=github only the bullets are printed, as the
# release text. Fails when the version has no notes.
#
# Usage: awk -v version=1.2.0 [-v target=github] -f .github/release-notes.awk CHANGES.txt

/^[^-[:space:]]/ {
    inTagged = (index($0, version " (") == 1)
    if (inTagged && target != "github") {
        print "# SpecSwap: Forever"
        print ""
        print "## " $0
        print ""
    }
    next
}

inTagged && /^- / {
    if (target != "github") {
        sub(/ \(#[0-9]+\)$/, "")
    }
    notes++
    print
}

END {
    if (notes == 0) {
        print "CHANGES.txt has no release notes under " version > "/dev/stderr"
        exit 1
    }
}
