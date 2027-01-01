#!/bin/zsh
set -eu
cd "$(dirname "$0")"
build="$(mktemp -d "$TMPDIR/gby-tests.XXXXXX")"
swift test --package-path Vendor/KubaiIcons --scratch-path "$build/KubaiIcons"
xcrun swiftc -swift-version 6 -module-cache-path "$build/modules" Sources/AppUpdate.swift Sources/PromptWaterfall.swift Sources/UsageDust.swift Sources/Catalog.swift Sources/SettingsArchive.swift Sources/SkillSources.swift Sources/SkillRemoval.swift Sources/Chinese.swift Sources/SkillIntent.swift Sources/AIRecognition.swift Sources/PromptStore.swift Sources/PromptTitle.swift Sources/IconCatalog.swift Sources/Thiings.swift Sources/LibraryLaunchPosition.swift Tests/Verify.swift -o "$build/test"
"$build/test" "$@"
