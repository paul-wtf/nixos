{ dotfiles, ... }:
{
  xdg.configFile."pipewire/pipewire.conf.d".source =
    "${dotfiles}/.config/pipewire/pipewire.conf.d";

  # Oxytide plays through PipeWire's ALSA plugin, so its sink ("sink_music_combined",
  # defined in dotfiles, 99-rodecaster-multichannel.conf) is set with alsa.rules.
  #
  # PipeWire only changes the rate of an idle DAC, and the RØDECaster loopback
  # keeps the D200 busy. force-rate 0 makes it follow the rate of Oxytide's
  # stream while that plays; everything else is resampled meanwhile.
  xdg.configFile."pipewire/client.conf.d/50-oxytide-target.conf".text = ''
    alsa.rules = [
      {
        matches = [ { application.process.binary = "oxytide" } ]
        actions = {
          update-props = {
            target.object = "sink_music_combined"
            node.force-rate = 0
          }
        }
      }
    ]
  '';

  xdg.configFile."pipewire/pipewire-pulse.conf.d/40-resample-quality.conf".text = ''
    stream.properties = { resample.quality = 10 }
  '';

  # The follower of the two USB clocks gets resampled continuously, so the DAC
  # drives and the RØDECaster follows; 3000 is above its highest default (2600).
  xdg.configFile."wireplumber/wireplumber.conf.d/51-alsa-clock-resample.conf".text = ''
    monitor.alsa.rules = [
      {
        matches = [ { node.name = "~alsa_.*" } ]
        actions = { update-props = { resample.quality = 10 } }
      }
      {
        matches = [ { node.name = "alsa_output.usb-SMSL_SMSL_USB_AUDIO-00.analog-stereo" } ]
        actions = { update-props = { priority.driver = 3000 } }
      }
    ]
  '';
}
