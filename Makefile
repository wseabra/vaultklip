SWIFT_ENV = HOME=/tmp/swift-home TMPDIR=/tmp CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache

.PHONY: all build test app dmg run install clean

all: app

build:
	mkdir -p /tmp/clang-module-cache /tmp/swift-home
	$(SWIFT_ENV) swift build --disable-sandbox

test:
	mkdir -p /tmp/clang-module-cache /tmp/swift-home
	$(SWIFT_ENV) swift test --disable-sandbox

app:
	bash Scripts/bundle_app.sh

dmg: app
	bash Scripts/create_dmg.sh

run: app
	open dist/VaultKlip.app

install: app
	rm -rf /Applications/VaultKlip.app
	cp -R dist/VaultKlip.app /Applications/VaultKlip.app
	@echo "Installed to /Applications/VaultKlip.app"

clean:
	rm -rf .build dist
