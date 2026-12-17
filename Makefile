# 便捷入口：在仓库根目录执行 make package 即可编译 CMCCNoAd
# 默认 rootless；编译 rootful 请执行：make package SCHEME=

SCHEME ?= rootless

.PHONY: all package clean

all: package

package:
	$(MAKE) -C CMCCNoAd package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=$(SCHEME)

clean:
	$(MAKE) -C CMCCNoAd clean
