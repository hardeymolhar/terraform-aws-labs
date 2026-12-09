#!/bin/bash

set -euxo pipefail

# The Auto Scaling group launches and replaces instances on its own, when
# Terraform is not running, so this script must not wait for anything pushed
# from the Mac (webserver-single does that for busybox). It uses python3,
# which ships with Amazon Linux 2023, so every new instance serves on boot.

# 1. Create the web server directory
mkdir -p /var/www
cd /var/www

# 2. Create the HTML page
cat > index.html <<HTML
<h1>Hello, World</h1>
<p>DB address: ${db_address}</p>
<p>DB port: ${db_port}</p>
HTML

# 3. Start the web server in the background
nohup python3 -m http.server "${server_port}" \
    --directory /var/www \
    > /var/log/httpd.log 2>&1 &
