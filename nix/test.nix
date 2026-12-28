# NixOS VM test for `services.omnigent`: the web UI comes up, the host
# connects, and the service user is confined to its granted paths.
self:
{ pkgs, ... }:
pkgs.testers.runNixOSTest {
  name = "omnigent-service";

  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ self.nixosModules.default ];
      virtualisation.memorySize = 2048;

      users.users.alice.isNormalUser = true;

      services.omnigent = {
        enable = true;
        paths = [
          "/home/alice/project"
          "/srv/projects"
        ];
      };

      systemd.tmpfiles.rules = [
        "d /home/alice/project 2770 alice omnigent -"
        "f /home/alice/secret 0644 alice users - top-secret"
        "d /srv/projects 2770 root omnigent -"
      ];

      environment.systemPackages = [
        pkgs.curl
        pkgs.util-linux
        pkgs.bubblewrap
      ];
    };

  testScript =
    { nodes, ... }:
    let
      inherit (pkgs) lib;
      # The service's own sandboxing, so the bwrap check below can't drift
      # from the module.
      hardening = lib.filterAttrs (
        name: _:
        lib.elem name [
          "User"
          "Group"
          "NoNewPrivileges"
          "PrivateTmp"
          "LockPersonality"
        ]
        || lib.hasPrefix "Protect" name
        || lib.hasPrefix "Restrict" name
      ) nodes.machine.systemd.services.omnigent.serviceConfig;
      props = lib.concatStringsSep " " (
        lib.mapAttrsToList (
          name: value: "-p ${name}=${if lib.isBool value then lib.boolToYesNo value else toString value}"
        ) hardening
      );
    in
    ''
      machine.wait_for_unit("omnigent.service")
      machine.wait_for_open_port(6767, timeout=180)
      machine.succeed("curl -sf -o /dev/null http://127.0.0.1:6767/")
      machine.wait_until_succeeds(
          "journalctl -u omnigent.service | grep -q 'Connected as'", timeout=120
      )

      # Run commands as the service user inside the service's mount namespace.
      pid = machine.succeed("systemctl show -p MainPID --value omnigent.service").strip()
      def as_service(cmd):
          return f"nsenter -t {pid} -m setpriv --reuid=omnigent --regid=omnigent --init-groups -- {cmd}"

      machine.succeed(as_service("touch /home/alice/project/ok /srv/projects/ok /var/lib/omnigent/ok"))
      machine.succeed("test -f /home/alice/project/ok")
      machine.fail(as_service("test -e /home/alice/secret"))
      machine.fail(as_service("touch /etc/nope"))
      machine.succeed(as_service("test -d /var/lib/omnigent/.omnigent"))

      # Omnigent sandboxes agent terminals with bubblewrap; it must still work
      # under the service's hardening (NoNewPrivileges, ProtectSystem, ...).
      machine.succeed(
          "systemd-run --wait --pipe ${props} "
          "bwrap --ro-bind /nix /nix --ro-bind /run /run --proc /proc --dev /dev "
          "--unshare-all -- /run/current-system/sw/bin/true"
      )
    '';
}
