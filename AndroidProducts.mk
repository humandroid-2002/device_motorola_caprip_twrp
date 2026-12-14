#
# Copyright (C) 2022 The Android Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Product Makefiles
PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/twrp_caprip.mk

# Lunch Choices
COMMON_LUNCH_CHOICES := \
    twrp_caprip-eng \
    twrp_caprip-user \
    twrp_caprip-userdebug
