SHELL := /bin/bash
APP := .build/Teum.app
DEST ?= $(HOME)/Applications/Teum.app
CONTENTS := $(APP)/Contents
INFO := Resources/Info.plist
ARTWORK := $(addprefix .build/Artwork/,day.png dusk.png icons.png)
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' $(INFO))
MIN_OS := $(shell /usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' $(INFO))
ARCH := $(shell uname -m)
SOURCES := $(sort $(wildcard Sources/*.swift))
LIBRARY := $(filter-out Sources/main.swift,$(SOURCES))
CORE := Sources/AppLanguage.swift Sources/DurationText.swift Sources/FocusSession.swift Sources/TimerHistory.swift Sources/TimerReadout.swift Sources/ReminderPrompt.swift Sources/Interruptions.swift Sources/FocusAdvice.swift Sources/WorkLedger.swift Sources/WorkHistory.swift Sources/ActivityDay.swift
SWIFT := xcrun swiftc -swift-version 5 -warnings-as-errors -file-prefix-map "$(CURDIR)"=.
NATIVE := $(SWIFT) -target $(ARCH)-apple-macosx$(MIN_OS)
WIDGET := .build/widget-check/TeumWidget.appex
ARCHIVE := Teum-$(VERSION)-macOS-universal.zip

.PHONY: build install test check check-ui check-app check-settings check-report check-load check-widget package screenshots

build: $(CONTENTS)/_CodeSignature/CodeResources

.build/Teum.icns: Scripts/MakeIcon.swift Makefile
	mkdir -p .build/Teum.iconset
	xcrun swift $< .build/Teum.iconset
	iconutil -c icns .build/Teum.iconset -o $@

.build/bin/%/Teum: $(SOURCES) $(INFO) Makefile
	mkdir -p $(@D)
	$(SWIFT) -target $*-apple-macosx$(MIN_OS) -O -whole-module-optimization $(SOURCES) -o $@

# The standalone AppKit checks also resolve Artwork relative to their bundle.
.build/Artwork/%.png: Resources/Artwork/%.png
	mkdir -p $(@D)
	cp $< $@

$(CONTENTS)/_CodeSignature/CodeResources: .build/bin/$(ARCH)/Teum .build/Teum.icns $(ARTWORK) $(INFO) LICENSE Makefile
	mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources/Artwork
	plutil -lint $(INFO)
	cp $(INFO) $(CONTENTS)/
	cp .build/Teum.icns LICENSE $(CONTENTS)/Resources/
	cp $(ARTWORK) $(CONTENTS)/Resources/Artwork/
	cp $< $(CONTENTS)/MacOS/Teum
	codesign --force --sign - --options runtime --timestamp=none $(APP)
	codesign --verify --strict $(APP)

install: build
	@Scripts/install.sh "$(APP)" "$(DEST)"

# Build a fresh bundle from the two slices, never from an installed app.
package: build .build/bin/arm64/Teum .build/bin/x86_64/Teum
	@Scripts/package.sh "$(APP)" "$(ARCHIVE)"

# No interactive UI or user settings are needed by these checks.
check: test check-load build check-widget

test:
	mkdir -p .build
	$(NATIVE) $(CORE) Tests/FocusSessionTests.swift Tests/ClockBoundaryTests.swift Tests/ActivityDayTests.swift -o .build/test-session
	.build/test-session

check-load:
	mkdir -p .build
	$(NATIVE) -O $(CORE) Tests/LedgerLoad.swift -o .build/check-load
	.build/check-load

# These tests use a separate preferences domain and a mock Shortcuts process.
check-ui: check-app check-settings check-report

check-app check-settings check-report: $(ARTWORK)

check-settings:
	mkdir -p .build
	$(NATIVE) $(LIBRARY) Tests/SettingsChecks.swift -o .build/test-settings
	.build/test-settings

check-app:
	mkdir -p .build
	$(NATIVE) $(LIBRARY) Tests/AppChecks.swift -o .build/test-app
	.build/test-app

check-report:
	mkdir -p .build
	$(NATIVE) $(LIBRARY) Tests/ReportChecks.swift -o .build/test-report
	.build/test-report

screenshots: check-report .build/Teum.icns
	mkdir -p docs/images
	cp .build/Teum.iconset/icon_128x128@2x.png docs/images/icon.png
	cp .build/day.png docs/images/report-light.png
	cp .build/dark.png docs/images/report-dark.png
	cp .build/reminder.png docs/images/reminder.png
	cp .build/reminders-en.png .build/reminders-ko.png docs/images/

# The WidgetKit prototype is intentionally excluded from the app.
check-widget:
	mkdir -p $(WIDGET)/Contents/MacOS
	plutil -lint Widget/Info.plist
	cp Widget/Info.plist $(WIDGET)/Contents/
	$(SWIFT) -target $(ARCH)-apple-macosx14.0 -O -parse-as-library -application-extension Widget/Shared.swift Widget/TeumWidget.swift -o $(WIDGET)/Contents/MacOS/TeumWidget
	$(NATIVE) -D TEUM_WIDGET -O $(SOURCES) Widget/Shared.swift Widget/Publisher.swift -o .build/widget-check/TeumHost
