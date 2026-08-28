{ lib
, stdenv
, fetchFromGitHub
, fetchurl
, autoconf
, automake
, boehmgc
, libunwind
, pkg-config
, perl
, autoPatchelfHook
, darwin
,
}:

let
  bootstrap = import ./bootstrap.nix {
    inherit
      lib
      stdenv
      fetchurl
      autoPatchelfHook
      ;
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "opendylan";
  version = "2026.2";

  src = fetchFromGitHub {
    owner = "dylan-lang";
    repo = "opendylan";
    rev = "d7e8c022b99478b94b3161ca0e3167ff83084963";
    hash = "sha256-gR8Hjd5yYsn4nHJXZExblDr/V8M98YVYFriBAclz//c=";
    fetchSubmodules = true;
  };

  postPatch = ''
    substituteInPlace configure.ac \
      --replace-fail 'MACOS_SDK=`xcrun --show-sdk-path`' 'MACOS_SDK=$SDKROOT'
    substituteInPlace Makefile.in \
      --replace-fail '3-stage-bootstrap: check-submodules \' '3-stage-bootstrap: \' \
      --replace-fail "git_version=\$(shell cd \$(abs_srcdir)/sources/app/deft && git describe --tags --always --match 'v*');" "git_version=v${finalAttrs.version}.0;" \
      --replace-fail ' built on $$(date -Iseconds)' ' built by nixpkgs'

    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      # getlogin(3) reports the daemon's login session user in the Darwin
      # sandbox, which differs from the account that owns newly-created files.
      substituteInPlace Makefile.in \
        --replace-fail \
          '$(BOOTSTRAP_3_ROOT)/bin/testworks-run $(TEST_LOADS)' \
          '$(BOOTSTRAP_3_ROOT)/bin/testworks-run $(TEST_LOADS) --skip test-expand-pathname --skip test-file-property'
    ''}
  '';

  nativeBuildInputs = [
    autoconf
    automake
    bootstrap
    perl
    pkg-config
  ] ++ lib.optionals stdenv.hostPlatform.isDarwin [ darwin.bootstrap_cmds ];

  buildInputs = [ boehmgc ] ++ lib.optionals stdenv.hostPlatform.isLinux [ libunwind ];

  preConfigure = ''
    ./autogen.sh
  '';

  strictDeps = true;

  buildPhase = ''
    runHook preBuild

    make 3-stage-bootstrap DYLAN_JOBS="$NIX_BUILD_CORES"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    make install-stage DYLAN_JOBS="$NIX_BUILD_CORES"

    runHook postInstall
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck

    make check DYLAN_JOBS="$NIX_BUILD_CORES"

    runHook postCheck
  '';

  meta = {
    homepage = "https://opendylan.org/";
    description = "Compiler and tools for the Dylan programming language";
    license = lib.licenses.mit;
    mainProgram = "dylan-compiler";
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
