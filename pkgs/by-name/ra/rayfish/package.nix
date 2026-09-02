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
  version = "0.4.0";

  src = fetchFromGitHub {
    owner = "rayfish";
    repo = "rayfish";
    tag = "v${finalAttrs.version}";
    hash = "sha256-pi31l83om5LCN6f1P3yOruOZyflxHxSG4PziPebAGOQ=";
  };

  cargoHash = "sha256-CGtfCh+2J2TOrS+XTLecs4DZjLqKW6CrH9miX0z4Nyg=";

  patches = [
    # The resolvconf DNS backend is gated on /sbin/resolvconf or
    # /usr/sbin/resolvconf existing, neither of which NixOS has, so the backend
    # is unreachable here. Probe PATH instead. Not yet submitted upstream;
    # replace this with the upstream link once it is.
    ./resolvconf-probe-path.patch
    ./reconnect-hello-welcome.patch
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
    substituteInPlace src/exit_node.rs src/tun.rs \
      --replace-fail 'Command::new("ip")' 'Command::new("${lib.getExe' iproute2 "ip"}")'
    substituteInPlace src/exit_node.rs \
      --replace-fail 'Command::new("nft")' 'Command::new("${lib.getExe nftables}")'
  '';

  nativeBuildInputs = [ installShellFiles ];

  checkFlags = [
    # These tests start the current user's login shell, which is deliberately
    # disabled for Nix's sandbox build users.
    "--skip=ssh::tests::a_session_knows_it_is_remote"
    "--skip=ssh::tests::agent_forwarding_hands_the_session_a_socket_that_reaches_the_client"
    "--skip=ssh::tests::concurrent_channels_keep_their_own_output_and_pty"
    "--skip=ssh::tests::every_channel_on_one_connection_runs_its_command"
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

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Peer-to-peer mesh VPN powered by iroh";
    homepage = "https://github.com/rayfish/rayfish";
    changelog = "https://github.com/rayfish/rayfish/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = lib.licenses.mpl20;
    mainProgram = "ray";
    maintainers = [ ];
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
