root@94236c402c62:/workspace/research/cluster/archive# ssh C04wsl
Warning: Permanently added 'c04wsl' (ED25519) to the list of known hosts.
Last login: Sat Sep 12 11:20:07 2026 from 127.0.0.1
root@c04wsl:~# rg --version; jq --version; parallel --version 
Command 'rg' not found, but can be installed with:
apt install ripgrep
Command 'jq' not found, but can be installed with:
apt install jq
Command 'parallel' not found, but can be installed with:
apt install moreutils  # version 0.69-1build1, or
apt install parallel   # version 20240222+ds-3