{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  installShellFiles,
  iproute2,
  nftables,
  nix-update-script,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "rayfish";
  version = "0.4.2-unstable-2026-09-23";

  src = fetchFromGitHub {
    owner = "rayfish";
    repo = "rayfish";
    rev = "9f19d875f82acaf51599c64fb2346994bebc62e4";
    hash = "sha256-o5Run5jUIcDFwTRZ1T3rm9/c/33YH3XnoVTq14ZjIU4=";
  };

  cargoHash = "sha256-bcIYlEWxh7v0zgRSEBHC0G/+5mcFRR8bjg8aooO0SNE=";

  patches = [
    # The resolvconf DNS backend is gated on /sbin/resolvconf or
    # /usr/sbin/resolvconf existing, neither of which NixOS has, so the backend
    # is unreachable here. Probe PATH instead. Not yet submitted upstream;
    # replace this with the upstream link once it is.
    ./resolvconf-probe-path.patch
  ];

  # `ip` and `nft` are invoked by the daemon, which systemd starts with the
  # stock PATH (/usr/sbin:/usr/bin:/sbin:/bin) — empty on NixOS. Wrapping the
  # binary is not an option: the daemon writes its own unit file from
  # std::env::current_exe(), which resolves past a wrapper to .ray-wrapped.
  #
  # Deliberately *not* substituted: systemctl/systemd-run (clients of whatever
  # systemd is PID 1, not the one we built against), nmcli and resolvconf
  # (clients of host daemons, only reached on hosts that ship their own copy).
  # Pinning those adds ~400 MiB of closure to talk to the wrong daemon.
  postPatch = lib.optionalString stdenv.hostPlatform.isLinux ''
    substituteInPlace src/exit_node.rs src/exit_node/linux.rs \
      --replace-fail 'Command::new("ip")' 'Command::new("${lib.getExe' iproute2 "ip"}")'
    substituteInPlace src/exit_node/linux.rs \
      --replace-fail 'Command::new("nft")' 'Command::new("${lib.getExe nftables}")'
  '';

  nativeBuildInputs = [ installShellFiles ];

  # Nix hands the builder a pty, so the CLI styles its output and the status
  # tests' plain-text substring checks miss across the ANSI escapes.
  preCheck = ''
    export NO_COLOR=1
  '';

  checkFlags = [
    # These tests start the current user's login shell, which is deliberately
    # disabled for Nix's sandbox build users.
    "--skip=ssh::tests::a_session_knows_it_is_remote"
    "--skip=ssh::tests::an_authenticated_session_outlives_the_login_grace"
    "--skip=ssh::tests::agent_forwarding_hands_the_session_a_socket_that_reaches_the_client"
    "--skip=ssh::tests::concurrent_channels_keep_their_own_output_and_pty"
    "--skip=ssh::tests::every_channel_on_one_connection_runs_its_command"
    "--skip=ssh::tests::keepalives_preserve_idle_sessions_and_close_unresponsive_clients"
    "--skip=ssh::tests::session_env_takes_locale_and_drops_the_rest"
    # Racy rather than sandbox-hostile: it signals a `sleep 30` session in a
    # loop but breaks out on channel Close, so on a loaded builder the channel
    # can close before an ExitSignal is observed and the assertion sees None.
    "--skip=ssh::tests::a_signal_request_reaches_the_session_process"
  ];

  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd ray \
      --bash <($out/bin/ray completions bash) \
      --fish <($out/bin/ray completions fish) \
      --zsh <($out/bin/ray completions zsh)
  '';

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };

  meta = {
    description = "Peer-to-peer mesh VPN powered by iroh";
    homepage = "https://github.com/rayfish/rayfish";
    changelog = "https://github.com/rayfish/rayfish/blob/${finalAttrs.src.rev}/CHANGELOG.md";
    license = lib.licenses.mpl20;
    mainProgram = "ray";
    maintainers = [ ];
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
