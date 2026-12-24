{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
}:

let
  version = "0.5.2";
  src = fetchurl {
    url = "https://github.com/hmfeng/calibre-zh-tts/releases/download/v${version}/zh-tts.zip";
    hash = "sha256-TWLcSMWgt0a1dMWPK39r6/ytTKdO8CioQgFGHkwNLQA=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "calibre-zh-tts";
  inherit version src;

  nativeBuildInputs = [ python3 ];
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    python3 ${./apply_patch.py} \
      ${src} \
      "$TMPDIR/zh-tts.zip" \
      ${./plugin}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$TMPDIR/zh-tts.zip" "$out/Chinese Read Aloud (zh-tts).zip"
    runHook postInstall
  '';

  meta = {
    description = "Patched zh-tts plugin for Calibre with Edge TTS v2 support and English UI";
    homepage = "https://github.com/hmfeng/calibre-zh-tts";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.all;
  };
}
