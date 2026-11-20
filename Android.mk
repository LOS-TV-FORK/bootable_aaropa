# Copyright 2009-2014, The Android-x86 Open Source Project
# Copyright 2024, BlissLabs
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
BUILD_TOP := $(shell pwd)

ifneq ($(filter x86%,$(TARGET_ARCH)),)
LOCAL_PATH := $(call my-dir)

RELEASE_OS_TITLE := LineageOS
SHORTEN_RELEASE_OS_TITLE := LOS21
VER := $(PRODUCT_VERSION_MAJOR).$(PRODUCT_VERSION_MINOR)

include $(CLEAR_VARS)
LOCAL_MODULE := iso_from_target_files
LOCAL_SRC_FILES := bin/iso_from_target_files
LOCAL_MODULE_CLASS := EXECUTABLES
LOCAL_MODULE_PATH := $(HOST_OUT)/bin

include $(BUILD_PREBUILT)

include $(CLEAR_VARS)
LOCAL_MODULE := repack_ramdisk_recovery
LOCAL_SRC_FILES := bin/repack_ramdisk_recovery
LOCAL_MODULE_CLASS := EXECUTABLES
LOCAL_MODULE_PATH := $(HOST_OUT)/bin

include $(BUILD_PREBUILT)

.PHONY: iso_scripts
iso_scripts: iso_from_target_files repack_ramdisk_recovery

# use squashfs or erofs for iso, unless explictly disabled
ifneq ($(USE_SQUASHFS),0)
MKSQUASHFS := $(HOST_OUT_EXECUTABLES)/mksquashfs$(HOST_EXECUTABLE_SUFFIX)

define build-squashfs-target
	$(hide) $(MKSQUASHFS) $(1) $(2) -noappend -comp zstd
endef
endif

ifneq ($(USE_EROFS),0)
MKEROFS := $(HOST_OUT_EXECUTABLES)/mkfs.erofs$(HOST_EXECUTABLE_SUFFIX)

define build-erofs-target
	$(hide) $(MKEROFS) -zlz4hc -C65536 $(2) $(systemimage_intermediates)
endef
endif

initrd_dir := $(LOCAL_PATH)/initrd
initrd_lib_dir := $(LOCAL_PATH)/initrd_lib

ifneq ($(shell test -d $(initrd_lib_dir) && echo exists), exists)
    $(error initrd_lib does not exist, have you run the download script yet ?)
endif

ifneq ($(USE_SQUASHFS),0)
systemimg  := $(PRODUCT_OUT)/system.$(if $(MKSQUASHFS),sfs,img)
else ifneq ($(USE_EROFS),0)
systemimg  := $(PRODUCT_OUT)/system.$(if $(MKEROFS),efs,img)
else
systemimg  := $(PRODUCT_OUT)/system.img
endif

TARGET_INITRD_OUT := $(PRODUCT_OUT)/initrd
INITRD_RAMDISK := $(TARGET_INITRD_OUT).img
$(INITRD_RAMDISK): $(initrd_bin) $(systemimg) $(TARGET_INITRD_SCRIPTS) | $(ACP) $(HOST_OUT_EXECUTABLES)/toybox
	$(hide) rm -rf $(TARGET_INITRD_OUT)
	mkdir -p $(addprefix $(TARGET_INITRD_OUT)/,android apex mnt proc scripts sys tmp)
	$(if $(TARGET_INITRD_SCRIPTS),$(ACP) -p $(TARGET_INITRD_SCRIPTS) $(TARGET_INITRD_OUT)/scripts)
	echo "VER=$(VER)" > $(TARGET_INITRD_OUT)/scripts/00-ver
	$(if $(RELEASE_OS_TITLE),echo "OS_TITLE=$(RELEASE_OS_TITLE)" >> $(TARGET_INITRD_OUT)/scripts/00-ver)
	$(if $(INSTALL_PREFIX),echo "INSTALL_PREFIX=$(INSTALL_PREFIX)" >> $(TARGET_INITRD_OUT)/scripts/00-ver)
	$(ACP) -dpr $(initrd_dir)/* $(initrd_lib_dir)/* $(TARGET_INITRD_OUT)
	cd $(TARGET_INITRD_OUT); find . | cpio -o | gzip -9 > ../initrd.img

.PHONY: initrdimage
initrdimage: $(INITRD_RAMDISK)

INSTALLED_RADIOIMAGE_TARGET += $(INITRD_RAMDISK)
INSTALLED_RADIOIMAGE_TARGET += $(PRODUCT_OUT)/ramdisk-recovery.img

BUILT_IMG := $(addprefix $(PRODUCT_OUT)/,initrd.img ramdisk-recovery.img) $(systemimg)
BUILT_IMG += $(if $(TARGET_PREBUILT_KERNEL),$(TARGET_PREBUILT_KERNEL),$(PRODUCT_OUT)/kernel)

ifneq ($(shell test -d $(LOCAL_PATH)/iso && echo exists), exists)
    $(error iso does not exist, have you run the download script yet ?)
endif

ISO_STAGING_FILES := $(shell find $(LOCAL_PATH)/iso -type f | sort -r)
ifeq ($(strip $(ISO_STAGING_FILES)),)
    $(error iso/ is empty — run bootable/aaropa/download.sh (NOT --initrd-only; it deletes iso/ and only restores initrd_lib) )
endif

ifneq ($(shell test -f $(LOCAL_PATH)/boot_hybrid.img && echo exists), exists)
    $(error boot_hybrid.img does not exist, have you run the download script yet ?)
endif

MOD_DATE := $(shell date +"%Y%m%d%H%M%S"00)

# There are 2 types of labels now, OS_LABEL & DISK_LABEL.
# OS_LABEL will be used for label in grub.cfg
# While DISK_LABEL will be used for label in iso

# OS_LABEL logic
OS_LABEL := $(if $(RELEASE_OS_TITLE),$(RELEASE_OS_TITLE),Android-x86)_$(shell date "+%Y%m%d")

# DISK_LABEL logic (Format: XXXXX_YYJJJ)
# Get date format: 2-digit year (%y) + 3-digit day of year (%j)
DISK_DATE_FORMAT := $(shell date "+%y%j")

ifneq ($(SHORTEN_RELEASE_OS_TITLE),)
    # Check if SHORTEN_RELEASE_OS_TITLE is exactly 5 characters long
    TITLE_LEN := $(shell echo -n "$(SHORTEN_RELEASE_OS_TITLE)" | wc -c)
    ifeq ($(TITLE_LEN),5)
        OS_PREFIX := $(SHORTEN_RELEASE_OS_TITLE)
    else
        # Print warning if format is incorrect and fallback to default
        $(warning SHORTEN_RELEASE_OS_TITLE [$(SHORTEN_RELEASE_OS_TITLE)] is not exactly 5 characters. Falling back to default A86xx)
        OS_PREFIX := A86xx
    endif
else
    # Default if undefined
    OS_PREFIX := A86xx
endif

OS_PREFIX_UPPER := $(shell echo "$(OS_PREFIX)" | tr '[:lower:]' '[:upper:]')
DISK_LABEL := $(OS_PREFIX_UPPER)_$(DISK_DATE_FORMAT)

BOOT_HYBRID := $(LOCAL_PATH)/boot_hybrid.img
iso_dir := $(PRODUCT_OUT)/iso
$(iso_dir): $(ISO_STAGING_FILES) | $(ACP)
	$(hide) rm -rf $@
	$(ACP) -pr $(dir $<) $@
	$(hide) sed -i "s|OS_TITLE|$(if $(RELEASE_OS_TITLE),$(RELEASE_OS_TITLE),Android-x86)|" $@/boot/grub/grub.cfg
	$(hide) sed -i "s|BlissOSLive|$(OS_LABEL)|" $@/boot/grub/grub.cfg
	$(hide) sed -i "s|ROOT=LABEL=[^ \"]*|ROOT=LABEL=$(DISK_LABEL)|" $@/boot/grub/grub.cfg
	$(hide) sed -i "s|CMDLINE|$(BOARD_KERNEL_CMDLINE)|" $@/boot/grub/grub.cfg
	$(hide) sed -i "s|VER|$(VER)|" $@/boot/grub/grub.cfg
	$(hide) echo "$(BOARD_KERNEL_CMDLINE)" > $@/cmdline.txt

ISO_IMAGE := $(PRODUCT_OUT)/lineage-$(LINEAGE_VERSION).iso
$(ISO_IMAGE): $(iso_dir) $(BUILT_IMG)
	@echo ----- Making iso image ------
	PATH="/sbin:/usr/sbin:/bin:/usr/bin"; \
	xorriso -as mkisofs -graft-points --modification-date=$(MOD_DATE) -b /boot/grub/i386-pc/eltorito.img \
		-no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info --grub2-mbr $(BOOT_HYBRID) \
		-hfsplus -apm-block-size 2048 -hfsplus-file-creator-type chrp tbxj /System/Library/CoreServices/.disk_label \
		-hfs-bless-by i /System/Library/CoreServices/boot.efi --efi-boot efi.img -efi-boot-part --efi-boot-image \
		--protective-msdos-label -o $@ $^ --sort-weight 0 / --sort-weight 1 /boot \
		-V "$(DISK_LABEL)"
	$(hide) $(SHA256) $(ISO_IMAGE) | sed "s|$(PRODUCT_OUT)/||" > $(ISO_IMAGE).sha256sum
	@echo "Package Complete: $(ISO_IMAGE)" >&2

# iso_img must not carry stale packages that other targets legitimately ship:
# classic TvSettings (shadows TvSettingsTwoPanel, same package name) and
# NativeInstaller (only meaningful for the native ISO). They may sit in
# staging from a previous build of another target, so strip them from the
# packed system.img right before squashing — a clean out is a no-op.
iso_strip_stamp := $(PRODUCT_OUT)/iso_strip.stamp
$(iso_strip_stamp): $(BUILT_SYSTEMIMAGE)
	$(hide) img=$(systemimage_intermediates)/system.img; stg=$(PRODUCT_OUT)/system; \
	rmcmds=$(PRODUCT_OUT)/iso_strip_rm.cmds; dircmds=$(PRODUCT_OUT)/iso_strip_rmdir.cmds; \
	: > $$rmcmds; : > $$dircmds; \
	pkgs="system_ext/priv-app/TvSettings$(if $(filter iso_img_native,$(MAKECMDGOALS)),, system_ext/priv-app/NativeInstaller)"; \
	for p in $$pkgs; do \
	  [ -d $$stg/$$p ] || continue; \
	  find $$stg/$$p \( -type f -o -type l \) | sed "s|^$$stg/|/|" | sed 's/^/rm /' >> $$rmcmds; \
	  find $$stg/$$p -mindepth 1 -type d | sed "s|^$$stg/|/|" | sort -r | sed 's/^/rmdir /' >> $$dircmds; \
	  echo "rmdir /$$p" >> $$dircmds; \
	done; \
	if [ -s $$rmcmds ]; then \
	  $(HOST_OUT_EXECUTABLES)/debugfs -w -f $$rmcmds $$img; \
	  $(HOST_OUT_EXECUTABLES)/debugfs -w -f $$dircmds $$img; \
	  $(HOST_OUT_EXECUTABLES)/e2fsck -y -f $$img; \
	  for p in $$pkgs; do rm -rf $$stg/$$p; done; \
	fi; \
	touch $@

# Hook always: classic TvSettings is stripped for every image target.
$(systemimg): $(iso_strip_stamp)
$(INTERNAL_OTA_PACKAGE_TARGET): $(iso_strip_stamp)

.PHONY: iso_img
iso_img: $(ISO_IMAGE)

# Native-installer ISO variant (LOS-TV): same pipeline as iso_img, but the
# external install.sfs payload is omitted — installation runs from live
# Android via the installer APK (packed in later). Deleting this block
# affects nothing else.
NATIVE_ISO_IMAGE := $(PRODUCT_OUT)/lineage-$(LINEAGE_VERSION)-native.iso
native_iso_dir := $(PRODUCT_OUT)/iso_native
$(native_iso_dir): $(iso_dir)
	$(hide) rm -rf $@
	$(ACP) -pr $< $@
	$(hide) rm -f $@/install.sfs
	$(hide) sed -i "/INSTALL=install.sfs/d" $@/boot/grub/grub.cfg
$(NATIVE_ISO_IMAGE): $(native_iso_dir) $(BUILT_IMG)
	@echo ----- Making native iso image ------
	PATH="/sbin:/usr/sbin:/bin:/usr/bin"; \
	xorriso -as mkisofs -graft-points --modification-date=$(MOD_DATE) -b /boot/grub/i386-pc/eltorito.img \
		-no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info --grub2-mbr $(BOOT_HYBRID) \
		-hfsplus -apm-block-size 2048 -hfsplus-file-creator-type chrp tbxj /System/Library/CoreServices/.disk_label \
		-hfs-bless-by i /System/Library/CoreServices/boot.efi --efi-boot efi.img -efi-boot-part --efi-boot-image \
		--protective-msdos-label -o $@ $^ --sort-weight 0 / --sort-weight 1 /boot \
		-V "$(DISK_LABEL)"
	$(hide) $(SHA256) $(NATIVE_ISO_IMAGE) | sed "s|$(PRODUCT_OUT)/||" > $(NATIVE_ISO_IMAGE).sha256sum
	@echo "Package Complete: $(NATIVE_ISO_IMAGE)" >&2

.PHONY: iso_img_native
iso_img_native: $(NATIVE_ISO_IMAGE)

endif
