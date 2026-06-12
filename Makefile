APP    := JoyKeys
BUNDLE := $(APP).app
BIN    := .build/release/$(APP)
DMG    := $(APP).dmg

.PHONY: build run dmg clean

build:
	swift build -c release
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS
	mkdir -p $(BUNDLE)/Contents/Resources
	cp $(BIN) $(BUNDLE)/Contents/MacOS/$(APP)
	cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	cp Resources/$(APP).icns $(BUNDLE)/Contents/Resources/$(APP).icns
	codesign --force --deep --sign - \
		--entitlements Resources/JoyKeys.entitlements \
		$(BUNDLE)
	@echo "Built $(BUNDLE)"

run: build
	open $(BUNDLE)

dmg: build
	rm -f $(DMG)
	rm -rf .dmg-staging
	mkdir -p .dmg-staging
	cp -R $(BUNDLE) .dmg-staging/
	ln -s /Applications .dmg-staging/Applications
	hdiutil create -volname "$(APP)" -srcfolder .dmg-staging -ov -format UDZO $(DMG)
	rm -rf .dmg-staging
	@echo "Built $(DMG)"

clean:
	rm -rf .build $(BUNDLE) $(DMG) .dmg-staging
