{
  # Builds leave the desktop responsive: one at a time, on 28 of the 32 threads.
  nix.settings = {
    max-jobs = 1;
    cores = 28;
  };

  # `cores` is only a hint to the build. One core of each CCD (0 and 8) stays free, because the
  # scheduler looks for an idle core within the CCD a program already runs on.
  systemd.services.nix-daemon.serviceConfig.AllowedCPUs = "1-7,9-15,17-23,25-31";
}
