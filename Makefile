TARGET_DIR=~/Library/Preferences/Renoise/V3.5.4/Scripts/Tools/com.duftetools.SimplePianoroll.xrnx/
PACKAGE_FILES=main.lua pianoroll thumbnail.png cover.png LICENSE
LUAJIT ?= luajit
ifeq ($(shell uname -s),Darwin)
FSWATCH_FLAGS ?= -m kqueue_monitor
endif

install:
	@echo "Installing Simple Pianoroll to $(TARGET_DIR)"
	@set -eu; \
	target="$(patsubst ~/%,$(HOME)/%,$(TARGET_DIR))"; \
	mkdir -p "$$target"; \
	installed_at="$$(date -u '+%Y-%m-%d %H:%M:%S UTC')"; \
	manifest="$$(mktemp "$$target/manifest.xml.XXXXXX")"; \
	trap 'rm -f "$$manifest"' EXIT; \
	sed "s|<BuildInfo>Dev</BuildInfo>|<BuildInfo>Dev · Installed: $$installed_at</BuildInfo>|" manifest.xml > "$$manifest"; \
	cp -R main.lua pianoroll "$$target"; \
	mv "$$manifest" "$$target/manifest.xml"

package package-dev:
	@set -eu; \
	build_info='$(if $(filter package-dev,$@),Dev,Stable)'; \
	suffix='$(if $(filter package-dev,$@),_dev)'; \
	version="$$(sed -n 's|.*<Version>\(.*\)</Version>.*|\1|p' manifest.xml)"; \
	api_version="$$(sed -n 's|.*<ApiVersion>\(.*\)</ApiVersion>.*|\1|p' manifest.xml)"; \
	package_name="com.duftetools.SimplePianoroll_v$${version}_api$${api_version}$$suffix.xrnx"; \
	stage="$$(mktemp -d)"; \
	trap 'rm -rf "$$stage"' EXIT; \
	cp -R $(PACKAGE_FILES) "$$stage"; \
	sed "s|<BuildInfo>Dev</BuildInfo>|<BuildInfo>$$build_info</BuildInfo>|" manifest.xml > "$$stage/manifest.xml"; \
	(cd "$$stage" && zip -rq "$$package_name" manifest.xml $(PACKAGE_FILES) -x '*/.DS_Store'); \
	mv "$$stage/$$package_name" "$$package_name"; \
	echo "Created $$package_name"

watch:
	@make install
	@echo "Watching Lua files and manifest.xml..."
	fswatch -ro $(FSWATCH_FLAGS) ./main.lua ./manifest.xml ./pianoroll | xargs -I{} make install

test:
	$(LUAJIT) tests/run.lua
	sh tests/package.sh

.DEFAULT_GOAL := install

.PHONY: install package package-dev watch test
