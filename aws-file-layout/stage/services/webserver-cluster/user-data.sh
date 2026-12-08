#!/bin/bash

set -euxo pipefail

# 1. Wait for Terraform to push busybox over SSH (up to 10 minutes).
#    busybox.net does not answer AWS addresses, so Terraform downloads it on
#    the Mac and copies it here. It arrives after this script has started.
for i in $(seq 1 120); do
  [ -s /tmp/busybox ] && break
  sleep 5
done

# Running as root, so no sudo. Fails (and set -e stops the script) if the
# file never arrived.
install -m 755 /tmp/busybox /usr/local/bin/busybox

# 2. Create the web server directory
mkdir -p /var/www
cd /var/www

# 3. Create the HTML page
cat > index.html <<EOF
<h1>Hello, World</h1>
<p>DB address: ${db_address}</p>
<p>DB port: ${db_port}</p>
EOF

# 4. Start the BusyBox HTTP server in the background
nohup /usr/local/bin/busybox httpd \
    -f \
    -p "${server_port}" \
    > /var/log/busybox-httpd.log 2>&1 &
