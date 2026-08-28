{ lib
, stdenv
, fetchurl
, autoPatchelfHook
,
}:

let
  version = "2026.2";

  sources = {
    aarch64-darwin = {
      hash = "sha256-NEAo38DxSq+LWancepb99tP3aXGYo8TEm6WnkngUAsU=";
    };
    aarch64-linux = {
      hash = "sha256-GEpmc2lHzvrg2IjRIBQzrC8+bgfEP8Rekb27UqzUgN8=";
    };
    x86_64-linux = {
      hash = "sha256-2Rfv7W2CquOjF0bu4KRugJWomNGD1zCtgZiWG176IZc=";
    };
  };

  source = sources.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "opendylan-bootstrap";
  inherit version;

  src = fetchurl {
    url = "https://github.com/dylan-lang/opendylan/releases/download/v${version}.0/opendylan-${version}-${stdenv.hostPlatform.system}.tar.bz2";
    inherit (source) hash;
  };

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    cp -R . "$out"

    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      substituteInPlace "$out/share/opendylan/build-scripts/config.jam" \
        --replace-fail "/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk" "$SDKROOT"
    ''}

    runHook postInstall
  '';

  meta = {
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames sources;
  };
}
