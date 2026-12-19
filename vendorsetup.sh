	# A/B, virtual A/B, recovery
	export FOX_AB_DEVICE=1
	export FOX_VIRTUAL_AB_DEVICE=1
	export FOX_RECOVERY_SYSTEM_PARTITION="/dev/block/mapper/system"
	export FOX_RECOVERY_VENDOR_PARTITION="/dev/block/mapper/vendor"
	export LC_ALL="C"
	export ALLOW_MISSING_DEPENDENCIES=true
	# Compression Binaries & Tools
	export FOX_USE_TAR_BINARY=1
	export FOX_USE_LZ4_BINARY=1
	export FOX_USE_SED_BINARY=1
	export FOX_USE_XZ_UTILS=1
	export FOX_USE_ZSTD_BINARY=1
	export FOX_DELETE_AROMAFM=1
	export FOX_REMOVE_AAPT=1
	export FOX_USE_BUSYBOX_BINARY=1
	export FOX_USE_GREP_BINARY=1
	export FOX_USE_DATE_BINARY=1
	export FOX_USE_FSCK_EROFS_BINARY=1
	export FOX_REPLACE_TOOLBOX_GETPROP=1
	export FOX_COMPRESS_EXECUTABLES=1
