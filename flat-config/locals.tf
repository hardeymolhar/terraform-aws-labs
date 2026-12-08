locals {
  # Key pair created by terraform_data.key_pair in main.tf. The account ID in
  # the name ties the key to this sandbox: a new sandbox has a new account ID,
  # so the next apply creates a new key for it.
  key_name = "${var.key_pair_name_prefix}-${data.aws_caller_identity.current.account_id}"

  # Where the private key is saved on this machine
  key_path = pathexpand("~/.ssh/aws/${local.key_name}.pem")

  # Boot script shared by the standalone instances and the launch template.
  # Runs once, as root, on first boot. Amazon Linux 2023 has no busybox, so it
  # is downloaded first, then used to serve index.html on var.server_port.
  web_user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    # 1. Install busybox (root already, so no sudo needed)
    curl -fsSL -o /usr/local/bin/busybox \
      https://busybox.net/downloads/binaries/1.35.0-x86_64-linux-musl/busybox
    chmod +x /usr/local/bin/busybox

    # 2. Serve a page from its own folder (user_data starts in /)
    mkdir -p /var/www
    cd /var/www
    echo "Hello, World" > index.html
    nohup /usr/local/bin/busybox httpd -f -p ${var.server_port} > /var/log/busybox-httpd.log 2>&1 &
  EOF

  # Values read back from the standalone instances, used by outputs.tf
  public_ips    = aws_instance.example.public_ip
  instance_name = aws_instance.example.tags["Name"]
}
