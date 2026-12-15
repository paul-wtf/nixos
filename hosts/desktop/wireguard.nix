{ ... }:
{
  # Native wireguard module instead of wg-quick so the endpoint hostname is
  # re-resolved periodically and recovers from boot-time DNS races.
  networking.wireguard.interfaces.mgmt = {
    ips = [ "10.40.0.159/24" ];
    privateKeyFile = "/etc/wireguard/mgmt.key";
    dynamicEndpointRefreshSeconds = 60;
    peers = [
      {
        publicKey = "rvbU+cSE+me4CO2Aduy2ReZUNMYcN8L1tjVDhO9hqVY=";
        allowedIPs = [ "10.1.90.0/24" "10.30.0.0/16" ];
        endpoint = "mgmt.as49581.net:13231";
        persistentKeepalive = 25;
        dynamicEndpointRefreshRestartSeconds = 10;
      }
    ];
  };
}
