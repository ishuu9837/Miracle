#!/bin/bash
# Pinned source-only arm64 build. Keep paths free of spaces for upstream Makefiles.
set -euo pipefail
target="$(cd "$(dirname "$0")/.." && pwd)/Resources/Engines/arm64/ffmpeg"
work=$(mktemp -d /tmp/miracle-media.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
cd "$work"
python3 -m venv v
v/bin/pip install cmake==3.31.6 pkgconf==2.4.3.post2
fetch() {
    curl --fail --location --retry 3 --proto '=https' --proto-redir '=https' "$1" -o "$2"
    echo "$3  $2" | shasum -a 256 -c -
}
fetch https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/refs/tags/n7.1.3 githubff.tar.gz e0b04c4b43d7e6d67cb6710334fb513adf13ac860532f30e1d0ac4c231f232fb
fetch https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.gz libogg-1.3.5.tar.gz 0eb4b4b9420a0f51db142ba3f9c64b333f826532dc0f48c6410ae51f4799b664
fetch https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.gz libvorbis-1.3.7.tar.gz 0e982409a9c3fc82ee06e08205b1355e5c6aa4c36bca58146ef399621b0ce5ab
fetch https://downloads.xiph.org/releases/opus/opus-1.5.2.tar.gz opus-1.5.2.tar.gz 65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1
fetch https://distfiles.macports.org/lame/lame-3.100.tar.gz lame-3.100.tar.gz ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e
fetch https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.5.0.tar.gz libwebp-1.5.0.tar.gz 7d6fab70cf844bf6769077bd5d7a74893f8ffd4dfb42861745750c63c2a5c92c
fetch https://storage.googleapis.com/aom-releases/libaom-3.12.1.tar.gz libaom-3.12.1.tar.gz 9e9775180dec7dfd61a79e00bda3809d43891aee6b2e331ff7f26986207ea22e
fetch https://codeload.github.com/webmproject/libvpx/tar.gz/refs/tags/v1.15.2 v1.15.2 26fcd3db88045dee380e581862a6ef106f49b74b6396ee95c2993a260b4636aa
fetch https://codeload.github.com/mirror/x264/tar.gz/31e19f92f00c7003fa115047ce50978bc98c3a0d x264-pin.gz d053c9d86988d6bc78237ca5205865c5ddf99c98ef4cd9927eec8f6d388f6dd9
export MACOSX_DEPLOYMENT_TARGET=13.0
export P=$PWD/install
export PATH="$P/bin:$PWD/v/bin:$PATH" PKG_CONFIG_PATH="$P/lib/pkgconfig" CFLAGS="-Os -g0 -I$P/include" LDFLAGS="-L$P/lib"
mkdir -p "$P"
auto(){ ( cd "$1"; shift; ./configure --prefix="$P" --disable-shared --enable-static "$@"; make -j4; make install; ); }
for component in audio mp3 webp vpx av1 x264; do (
case $component in
audio)
tar xf libogg*gz; tar xf libvorbis*gz; tar xf opus*gz; auto libogg-1.3.5; sed -i.bak "s/-force_cpusubtype_ALL//g" libvorbis-1.3.7/configure; auto libvorbis-1.3.7 --with-ogg="$P" --disable-oggtest; auto opus-1.5.2 --disable-extra-programs --disable-doc;;
mp3)
tar xf lame*gz; auto lame-3.100 --disable-frontend --disable-decoder --disable-dependency-tracking --build=arm-apple-darwin;;
webp)
tar xf libwebp*gz; auto libwebp-1.5.0 --disable-tools --disable-gl --disable-sdl --disable-tiff --disable-jpeg --disable-png;;
vpx)
tar xf v1.15.2; cd libvpx-1.15.2; ./configure --prefix="$P" --target=arm64-darwin20-gcc --disable-examples --disable-unit-tests --disable-tools --disable-docs --disable-shared; make -j4; make install;;
av1)
tar xf libaom*gz; cmake -S libaom-3.12.1 -B buildaom -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_BUILD_TYPE=MinSizeRel -DENABLE_TESTS=0 -DENABLE_EXAMPLES=0 -DENABLE_TOOLS=0 -DENABLE_DOCS=0; cmake --build buildaom -j6 --target install;;
x264)
tar xf x264-pin.gz; cd x264-31*; ./configure --prefix="$P" --disable-cli --enable-static --disable-opencl; make -j4; make install;;
esac
); done
tar xf githubff.tar.gz
export MACOSX_DEPLOYMENT_TARGET=13.0 P=$PWD/install
export PKG_CONFIG_PATH="$P/lib/pkgconfig" PATH="$(echo "$PWD"/v/lib/python*/site-packages/pkgconf/.bin):$PATH"
cd FFmpeg-n7.1.3
./configure --prefix="$P" --arch=arm64 --cc=clang --disable-autodetect --disable-network --disable-debug --disable-doc --disable-ffplay --disable-ffprobe --disable-everything --enable-small --enable-gpl --enable-static --disable-shared --extra-cflags="-I$P/include -Os" --extra-ldflags="-L$P/lib" --pkg-config=pkgconf --pkg-config-flags=--static --enable-zlib --enable-videotoolbox --enable-audiotoolbox --enable-libx264 --enable-libvpx --enable-libwebp --enable-libaom --enable-libmp3lame --enable-libopus --enable-libvorbis \
--enable-encoder=h264_videotoolbox,libx264,libvpx_vp9,libaom_av1,libwebp,libmp3lame,libopus,libvorbis,flac,pcm_s16le,pcm_s16be,aac,wmav2,mpeg4,wmv2,gif,png,mjpeg,bmp,tiff,wrapped_avframe \
--enable-decoder=h264,hevc,libaom_av1,av1,vp8,vp9,mpeg4,mpeg2video,mpeg1video,prores,mjpeg,wmv1,wmv2,wmv3,vc1,msmpeg4v3,png,bmp,tiff,webp,gif,aac,aac_latm,mp3,mp3float,mp2,alac,opus,vorbis,flac,wmav1,wmav2,wmapro,wmalossless,ac3,eac3,'pcm_*',rawvideo,wrapped_avframe \
--enable-parser=aac,ac3,av1,mpegaudio,flac,gif,h264,hevc,mjpeg,mpeg4video,mpegvideo,opus,png,vorbis,vp8,vp9,webp \
--enable-demuxer=mov,matroska,avi,asf,mp3,ogg,flac,wav,aiff,aac,gif,image2,image2pipe,'*_pipe' \
--enable-muxer=mp4,mov,matroska,webm,avi,asf,mp3,ipod,wav,flac,ogg,opus,aiff,gif,avif,webp,image2,image2pipe,null,segment \
--enable-protocol=file,pipe --enable-indev=lavfi --enable-filter=scale,format,pad,drawbox,aeval,aresample,aformat,fps,split,palettegen,paletteuse,testsrc2,color,sine,transpose,hflip,vflip,trim,atrim,null,anull,buffer,buffersink,abuffer,abuffersink
make -j8 ffmpeg
strip -S -x ffmpeg
codesign -s - -f ffmpeg
mkdir -p "$(dirname "$target")"
install -m755 ffmpeg "$target"
