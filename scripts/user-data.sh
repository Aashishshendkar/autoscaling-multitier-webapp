#!/bin/bash
# user-data.sh
# Bootstrap script run on every instance launched by the Auto Scaling Group

set -e

# Install and start Nginx
dnf install -y nginx
systemctl enable nginx

# Simple health check endpoint for the ALB target group
mkdir -p /usr/share/nginx/html
cat <<'EOF' > /usr/share/nginx/html/health
OK
EOF

# Basic index page showing which instance served the request (useful for demoing load balancing)
INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)
cat <<EOF > /usr/share/nginx/html/index.html
<html>
  <body>
    <h1>Auto-Scaling Web App</h1>
    <p>Served by instance: ${INSTANCE_ID}</p>
  </body>
</html>
EOF

systemctl start nginx
