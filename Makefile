# Santa's Sleigh ports: C64 and unexpanded VIC-20. `make help` lists the targets.

# --- External tools: tools.cfg (not checked in - copy tools.cfg.tmpl) can set any of
# them; anything not set is run by its plain name from PATH.  The run-*.sh scripts read
# the same file.
-include tools.cfg
tilde = $(patsubst ~%,$(HOME)%,$(1))
ifneq ($(strip $(CC65_HOME)),)
CC65_HOME := $(call tilde,$(CC65_HOME))
export CC65_HOME
CA65   ?= $(CC65_HOME)/bin/ca65
LD65   ?= $(CC65_HOME)/bin/ld65
endif
CA65   ?= ca65
LD65   ?= ld65
PYTHON ?= python3
C1541  ?= c1541
ZIP    ?= zip
override CA65  := $(call tilde,$(CA65))
override LD65  := $(call tilde,$(LD65))
override C1541 := $(call tilde,$(C1541))

C64_DISC := build/santa.d64
VIC_DISC := build/santa-vic.d64

all: c64 vic ## both versions

help: ## list the targets (this)
	@grep -h -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | sed -e 's/:.*## /\t/' | expand -t 14

# --- C64 ---------------------------------------------------------------
c64: $(C64_DISC) ## C64 disc image -> build/santa.d64

build/santa.prg: src/santa.s src/data.inc santa.cfg
	@mkdir -p build
	$(CA65) -g -I src -o build/santa.o src/santa.s
	$(LD65) -C santa.cfg -o $@ -Ln build/santa.lbl -m build/santa.map build/santa.o

$(C64_DISC): build/santa.prg
	$(C1541) -format "santa,as" d64 $@ -write $< santa >/dev/null

run: $(C64_DISC) ## build and run the C64 version in VICE
	./run-c64.sh

test: build/santa.prg ## headless test of the C64 program
	$(PYTHON) tests/test_santa.py

# --- Unexpanded VIC-20 -------------------------------------------------
vic: $(VIC_DISC) ## VIC-20 disc image -> build/santa-vic.d64

build/vic.prg: src/vic.s src/vicu.inc vic.cfg
	@mkdir -p build
	$(CA65) -g -I src -o build/vic.o src/vic.s
	$(LD65) -C vic.cfg -o $@ -Ln build/vic.lbl -m build/vic.map build/vic.o

build/vicload.prg: src/vicload.s vicload.cfg
	@mkdir -p build
	$(CA65) -o build/vicload.o src/vicload.s
	$(LD65) -C vicload.cfg -o $@ build/vicload.o

$(VIC_DISC): build/vicload.prg build/vic.prg
	$(C1541) -format "santa,vc" d64 $@ -write build/vicload.prg santa -write build/vic.prg game >/dev/null

run-vic: $(VIC_DISC) ## build and run the VIC-20 version in VICE
	./run-vic20.sh

test-vic: build/vic.prg ## headless test of the VIC-20 program
	$(PYTHON) tests/test_vic.py

# --- Data from the original program ------------------------------------
# src/data.inc and src/vicu.inc are checked in. To remake them (after changing
# tools/gen.py) you need your own copy of the original tokenised BASIC program.
data: ## remake src/*.inc: make data BASIC=path/to/the/program
	@test -n "$(BASIC)" || { echo "data: BASIC=path/to/the/program needed"; exit 1; }
	$(PYTHON) tools/gen.py "$(BASIC)" src/data.inc src/vicu.inc

# --- Release zips ------------------------------------------------------
# One per machine: its disc image, its run script (which never builds), tools.cfg.tmpl and
# the README - unzip, optionally copy the template to tools.cfg, run.
ZIPS := build/zip/santa-c64.zip build/zip/santa-vic20.zip

zips: $(ZIPS) ## both release zips -> build/zip/

build/zip/santa-c64.zip: $(C64_DISC) run-c64.sh tools.cfg.tmpl README.md
build/zip/santa-vic20.zip: $(VIC_DISC) run-vic20.sh tools.cfg.tmpl README.md
$(ZIPS):
	@mkdir -p build/zip
	@rm -f $@
	$(ZIP) -j -X $@ $^

# --- Releases (the same rules as ../glider-4.0) ------------------------
# make release                  the release zips, named with the version, plus VERSION.txt inside
#                               each and SHA256SUMS -> build/release/ (committed tree only)
# make publish TAG=v0.1.0       tag it, push the tag, and a GitHub release with those zips
#                               (gh, logged in); a "-" in the tag makes it a pre-release.
#                               The release notes are that tag's "## vX.Y.Z" section of
#                               CHANGELOG.md. DRY=1 prints what it would do.
# The version is `git describe`: the tag itself on a tagged commit, else tag-N-gHASH.
VERSION := $(shell git describe --tags --always 2>/dev/null)

# The release notes are the "## <TAG>" section of CHANGELOG.md (to the next "## "); publish
# refuses a tag with no section. CHANGELOG.md is kept by hand, newest version first.
NOTES = awk -v t='$(TAG)' '$$0 ~ "^\#\# \\[?" t "\\]?( |$$)" {p=1; next} /^\#\# /{p=0} p' CHANGELOG.md

release: ## versioned zips + SHA256SUMS -> build/release/ (refuses uncommitted changes)
	@git diff --quiet HEAD -- || { echo "release: uncommitted changes - commit first"; exit 1; }
	$(MAKE) zips
	@rm -rf build/release && mkdir -p build/release
	@printf '%s\n' "santa $(VERSION)" "commit $$(git rev-parse HEAD)" "built $$(date -u +%Y-%m-%dT%H:%MZ)" > build/release/VERSION.txt
	@for z in $(ZIPS); do n=$$(basename $$z .zip); cp $$z build/release/$$n-$(VERSION).zip; \
	  $(ZIP) -j -X -q build/release/$$n-$(VERSION).zip build/release/VERSION.txt; done
	cd build/release && sha256sum *.zip > SHA256SUMS
	@ls -l build/release

publish: ## tag TAG=vX.Y.Z[-xxx], push it, and attach build/release/ to a GitHub release (gh)
	@test -n "$(TAG)" || { echo "publish: TAG=vX.Y.Z[-xxx] needed"; exit 1; }
	@git diff --quiet HEAD -- || { echo "publish: uncommitted changes - commit first"; exit 1; }
	@git rev-parse -q --verify "refs/tags/$(TAG)" >/dev/null && { echo "publish: tag $(TAG) exists"; exit 1; } || true
	@$(NOTES) | grep -q '[^[:space:]]' || { echo "publish: CHANGELOG.md has no '## $(TAG)' section with text in it"; exit 1; }
	$(if $(DRY),@echo "would: git tag $(TAG); make release; git push origin $(TAG); gh release create $(TAG) build/release/*.zip build/release/SHA256SUMS --title $(TAG) --notes-file <the '## $(TAG)' section of CHANGELOG.md> $(if $(findstring -,$(TAG)),--prerelease)"; echo "---- release notes ----"; $(NOTES),\
	  git tag $(TAG) && $(MAKE) release && $(NOTES) > build/release/NOTES.md && git push origin $(TAG) && \
	  gh release create $(TAG) build/release/*.zip build/release/SHA256SUMS --title $(TAG) --notes-file build/release/NOTES.md $(if $(findstring -,$(TAG)),--prerelease))

clean: ## remove build/
	rm -rf build

.PHONY: all help data c64 run test vic run-vic test-vic zips release publish clean
