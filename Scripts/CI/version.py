#!/usr/bin/env python3
"""Checks that `swift-math version` names the newest release of CHANGELOG.md.

Usage: python3 Scripts/CI/version.py

The version lives in Sources/SwiftMathCLI/Version.swift. A release renames the
"Unreleased" section of the changelog and changes that file in the same pull
request; this check fails when one changes without the other.
"""
import os, re, sys

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
source = open(os.path.join(REPO, 'Sources', 'SwiftMathCLI', 'Version.swift')).read()
declared = re.search(r'let swiftMathVersion = "([^"]+)"', source).group(1)
releases = re.findall(r'^## (\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?) \(', open(os.path.join(REPO, 'CHANGELOG.md')).read(), re.M)
if not releases:
    sys.exit('CHANGELOG.md names no release')
if declared != releases[0]:
    sys.exit(f'Version.swift says {declared}, but the newest release in CHANGELOG.md is {releases[0]}')
print(f'swift-math {declared} is the newest release in CHANGELOG.md')
