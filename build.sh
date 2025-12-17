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
        echo "[INFO] Fetch: $url"
        mkdir -p "$dir"
        cd "$dir"

        if [[ "$url" == *.txt ]]; then
            echo "[INFO] TXT detected. Fetching real toolchain URL via curl..."

            # อ่านบรรทัดแรกที่ไม่ว่าง
            REAL_URL=$(curl -s "$url" | grep -v '^$' | head -n 1)

            if [ -z "$REAL_URL" ]; then
                echo "[ERROR] Failed to extract URL from TXT!"
                exit 1
            fi

            echo "[INFO] Real toolchain URL: $REAL_URL"
            url="$REAL_URL"
        fi

        FILENAME=$(basename "$url")

        echo "[INFO] Download: $FILENAME"
        wget -q -O "$FILENAME" "$url"

        echo "[INFO] Extract: $FILENAME"

        case "$FILENAME" in
            *.tar.gz|*.tgz)
                tar -zxf "$FILENAME"
                ;;
            *.tar.xz)
                tar -Jxf "$FILENAME"
                ;;
            *.tar.zst|*.tar.zstd)
                if command -v unzstd >/dev/null 2>&1; then
                    unzstd "$FILENAME" --stdout | tar xf -
                else
                    zstd --decompress "$FILENAME" --stdout | tar xf -
                fi
                ;;
            *.tar)
                tar -xf "$FILENAME"
                ;;
            *)
                echo "[ERROR] Unknown archive: $FILENAME"
                exit 1
                ;;
        esac

        rm -f "$FILENAME"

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
        CC="clang" \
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
    
    Patch_KPM
    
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

}

Patch_KPM() {
    cd out/arch/arm64/boot
    curl -LSs "https://raw.githubusercontent.com/ShirkNeko/SukiSU_patch/refs/heads/main/kpm/patch_linux" -o patch
    chmod +x patch
    ./patch

    if [ $? -eq 0 ]; then
        rm -f Image
        mv oImage Image
        echo "Image file repair complete"
    else
        echo "KPM Patch Failed, Use Original Image"
    fi

    cd ../../../../
}

########################################
# Toolchains
########################################

check_and_wget "$CLANG" \
  "https://raw.githubusercontent.com/PurrrsLitterbox/LLVM-weekly/refs/heads/main/latestlink.txt"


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