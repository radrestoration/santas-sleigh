# Santa's Sleigh ports: C64 and unexpanded VIC-20. `make help` lists the targets.

# --- External tools: tools.cfg (not checked in - copy tools.cfg.tmpl) can set any of
# them; anything not set is run by its plain name from PATH.  The run-*.sh scripts read
# the same file.
-include tools.cfg
tilde = $(patsubst ~%,$(HOME)%,$(1))
RAD_TOOLS ?= $(firstword $(wildcard ../tools/rad-tools ../../tools/rad-tools ../../../tools/rad-tools ../rad-tools))
override RAD_TOOLS := $(call tilde,$(RAD_TOOLS))
ifneq ($(strip $(CC65_HOME)),)
CC65_HOME := $(call tilde,$(CC65_HOME))
export CC65_HOME
CA65   ?= $(CC65_HOME)/bin/ca65
LD65   ?= $(CC65_HOME)/bin/ld65
endif
CA65   ?= ca65
LD65   ?= ld65
PYTHON ?= python3
ZIP    ?= zip
override CA65  := $(call tilde,$(CA65))
override LD65  := $(call tilde,$(LD65))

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
	$(RAD_D64) $@ "santa,as" $< santa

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
	$(RAD_D64) $@ "santa,vc" build/vicload.prg santa build/vic.prg game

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

# --- Releases: the shared rules in rad-tools (mk/port.mk: make release, make publish TAG=vX.Y.Z, make check-release; see release.mk's header) ---
RELEASE_NAME    := santa
RELEASE_ZIPS    := $(ZIPS)
RELEASE_ZIPCMD  := $(ZIP)
-include $(RAD_TOOLS)/mk/port.mk
ifndef RAD_PORT_MK
release publish check-release:
	@echo "$@: needs rad-tools (RAD_TOOLS=/path/to/rad-tools in tools.cfg, or a tools/rad-tools folder beside the ports)" >&2; exit 1
endif
RAD_D64 ?= $(error making the discs needs rad-tools with c64/d64.py (RAD_TOOLS=/path/to/rad-tools in tools.cfg))

clean: ## remove build/
	rm -rf build

.PHONY: all help data c64 run test vic run-vic test-vic zips release publish check-release clean
