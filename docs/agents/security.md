# Security risks in the homelab

The shared rules say to name the security risks of a change. Examples of
what that means here:

- **Weaker login:** say from where the service becomes reachable without
  one: the LAN, any pod in the cluster, a Coder workspace.
- **Ways around it:** a service protected only at the ingress (Traefik,
  oauth2-proxy) is still open to anything that can reach its Service
  directly.
- **Who gains access:** oauth2-proxy lets every Dex user through, so
  adding a Dex user grants access to every service behind it.
- **Where secrets live:** new copies in Bitwarden, Git or another
  cluster, and who can read them.
- **How far a break-in reaches:** a CA key can mint trusted certs for
  every device; an admin UI can change DNS for the whole network.
