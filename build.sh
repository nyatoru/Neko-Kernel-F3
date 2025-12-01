#!/bin/bash
set -e

########################################
# NekoKernel Build Configuration
########################################
VERSION="1.0"
BUILD=1
PREFIX="n"
DESC="Neko Kernel"
DEVICE="alioth"
TYPE="test"
LEVEL=1
EXTRA=""
########################################

rm -rf out
KERNEL="$PWD"

CLANG="$KERNEL/clang"
GCC_ARM="$KERNEL/arm-linux-androideabi-4.9"
GCC_AARCH64="$KERNEL/aarch64-linux-android-4.9"

########################################
# Quiet Downloader
########################################

check_and_clone() {
    local dir="$1"
    local repo="$2"
    local name="$3"

    if [ ! -d "$dir" ]; then
        git clone -q "$repo" "$name"
    fi
}

check_and_wget() {
    local dir="$1"
    local url="$2"

    if [ ! -d "$dir" ]; then
        mkdir -p "$dir"
        cd "$dir"
        wget -q -O clang.tar.gz "$url"
        tar -zxf clang.tar.gz
        rm -f clang.tar.gz
        cd "$KERNEL"
    fi
}

########################################
# Build Kernel
########################################

build() {
    START=$(date +%s)

    ANYKERNEL="$KERNEL/AnyKernel"
    if [ ! -d "$ANYKERNEL" ]; then
        git clone -q https://github.com/TIMISONG-dev/Anykernel.git "$ANYKERNEL"
    fi

    IMG="$ANYKERNEL/Image"
    DTB="$ANYKERNEL/dtb"
    DTBO="$ANYKERNEL/dtbo.img"
    
    mkdir -p "$ANYKERNEL"

    make O="$OUT" \
         "${DEVICE}_defconfig" \
         vendor/xiaomi/sm8250-common.config

    make -j"$(nproc)" \
        O="$OUT" \
        CC="ccache clang" \
        HOSTCC=gcc \
        LD=ld.lld \
        AS=llvm-as \
        AR=llvm-ar \
        NM=llvm-nm \
        OBJCOPY=llvm-objcopy \
        OBJDUMP=llvm-objdump \
        STRIP=llvm-strip \
        LLVM=1 \
        LLVM_IAS=1 \
        2>&1 | tee build.log

    cp "$OUT/arch/arm64/boot/Image" "$IMG"
    find "$OUT/arch/arm64/boot/dts" -name '*.dtb' -exec cat {} + > "$DTB"

    if [ -f "$OUT/arch/arm64/boot/dtbo.img" ]; then
      cp "$OUT/arch/arm64/boot/dtbo.img" "$DTBO"
    else
      echo "[WARN] dtbo.img not found, skipping."
    fi

    END=$(date +%s)
    ELAPSED=$((END - START))

    echo "[OK] Build finished in ${ELAPSED}s"

    RELEASE_DIR="$KERNEL/release"
    mkdir -p "$RELEASE_DIR"

    BUILD_DATE=$(date '+%Y-%m-%d_%H-%M-%S')
    ZIPFILE="$RELEASE_DIR/NekoKernel-$DEVICE-$BUILD_DATE.zip"

    cd "$ANYKERNEL"
    7z a -mx9 "$ZIPFILE" * -x!*.zip >/dev/null

    echo "[OK] Created ZIP: $ZIPFILE"
}

########################################
# Toolchains
########################################

check_and_wget "$CLANG" \
    "https://github.com/ZyCromerZ/Clang/releases/download/20.0.0git-20250129-release/Clang-20.0.0git-20250129.tar.gz"

check_and_clone "$GCC_ARM" \
    "https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_arm_arm-linux-androideabi-4.9" \
    "arm-linux-androideabi-4.9"

check_and_clone "$GCC_AARCH64" \
    "https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9" \
    "aarch64-linux-android-4.9"

export PATH="$CLANG/bin:$GCC_AARCH64/bin:$GCC_ARM/bin:$PATH"
export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export CROSS_COMPILE_COMPAT=arm-linux-gnueabi-
export KBUILD_BUILD_USER="NekoLabs"
export KBUILD_BUILD_HOST="neko-kernel"

########################################
# Build Flow
########################################
OUT="out"

build