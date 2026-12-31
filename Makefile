SIGN_IDENTITY ?= -
APP = build/MacEqualizer.app
TARGET = $(shell uname -m)-apple-macosx14.2
.PHONY: build run test
build:
	mkdir -p build
	xcrun clang -target $(TARGET) -O2 -fobjc-arc -Wall -c Sources/Audio.m -o build/Audio.o
	xcrun swiftc -target $(TARGET) -module-cache-path build/modules -parse-as-library -O -import-objc-header Sources/Audio.h Sources/App.swift Sources/Profiles.swift build/Audio.o -framework CoreAudio -o build/MacEqualizer
	temp=$$(mktemp -d) && stage="$$temp/MacEqualizer.app" && \
	mkdir -p "$$stage/Contents/MacOS" && \
	cp -RX Resources "$$stage/Contents/" && \
	cp Info.plist "$$stage/Contents/" && \
	mv build/MacEqualizer "$$stage/Contents/MacOS/" && \
	strip -x "$$stage/Contents/MacOS/MacEqualizer" && \
	codesign --force --sign "$(SIGN_IDENTITY)" "$$stage" && \
	codesign --verify --strict "$$stage" && \
	mkdir -p $(APP) && cp -RX "$$stage/Contents" $(APP)/ && \
	codesign --verify $(APP) && \
	rm -r "$$temp"

# Use a consistent Apple Development identity for local privacy permissions.
.PHONY: local
local:
	$(MAKE) build SIGN_IDENTITY="Apple Development"

run: build
	open $(APP)

test:
	plutil -lint Resources/*.lproj/*.strings
	mkdir -p build
	xcrun clang -Wall -O2 Tests/FilterTests.c -o build/filter-tests
	build/filter-tests
	xcrun swiftc -module-cache-path build/modules Sources/Profiles.swift Tests/ProfileTests.swift -o build/profile-tests
	build/profile-tests

.PHONY: release
release: override SIGN_IDENTITY = -
release: test build
	ditto -c -k --norsrc --keepParent $(APP) build/MacEqualizer-$(shell uname -m).zip
	cd build && shasum -a 256 MacEqualizer-$(shell uname -m).zip > SHA256SUMS.txt

.PHONY: icons
icons:
	mkdir -p build/AppIcon.iconset
	xcrun swiftc -O -module-cache-path build/modules Artwork/DrawIcon.swift -o build/draw-icon
	build/draw-icon
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
