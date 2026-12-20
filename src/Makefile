all: fxs
.PHONY: all install

# Include standard NCS examples build definitions and rules
include $(NCS_DIR)/src/ncs/build/include.ncs.mk

SRC = $(wildcard yang/*.yang)
DIRS = ../load-dir
FXS = $(SRC:yang/%.yang=../load-dir/%.fxs)

## Uncomment and patch the line below if you have a dependency to a NED
## or to other YANG files
# YANGPATH += ../../<ned-name>/src/ncsc-out/modules/yang \
#     ../../<pkt-name>/src/yang

NCSCPATH   = $(YANGPATH:%=--yangpath %)
YANGERPATH = $(YANGPATH:%=--path %)

fxs: $(DIRS) $(FXS)

$(DIRS):
	mkdir -p $@

../load-dir/%.fxs: yang/%.yang | $(DIRS)
	$(NCSC) `ls $*-ann.yang  > /dev/null 2>&1 && echo "-a $*-ann.yang"` \
		--fail-on-warnings \
		$(NCSCPATH) \
		-c -o $@ $<

install:
	@vsn_out=$$(ncs --status | grep vsn); \
	echo "$$vsn_out"; \
	if echo "$$vsn_out" | grep -q "6\.8"; then \
		src_script="show-mcp-tools-advertised-6.8.sh"; \
	else \
		src_script="show-mcp-tools-advertised.sh"; \
	fi; \
	cp -v "$$src_script" "$(NCS_DIR)/bin/show-mcp-tools-advertised.sh"; \
	chmod +x "$(NCS_DIR)/bin/show-mcp-tools-advertised.sh"

clean:
	rm -rf $(DIRS)
.PHONY: clean

