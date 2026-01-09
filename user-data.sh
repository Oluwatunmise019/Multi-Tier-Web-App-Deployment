#!/bin/bash
set -e

# Update system
dnf update -y

# Install required packages
dnf install -y docker mysql jq awscli

# Start and enable Docker
systemctl start docker
systemctl enable docker

# Add ec2-user to docker group
usermod -a -G docker ec2-user

# Install CloudWatch agent
wget https://s3.amazonaws.com/amazoncloudwatch-agent/amazon_linux/amd64/latest/amazon-cloudwatch-agent.rpm
rpm -U ./amazon-cloudwatch-agent.rpm

# Create application directory
mkdir -p /opt/app
cd /opt/app

# Get database password from Secrets Manager
DB_PASSWORD=$(aws secretsmanager get-secret-value --secret-id "${secret_arn}" --region "${region}" --query 'SecretString' --output text | jq -r '.password')

# Create a simple web application
cat << 'EOF' > app.py
import os
import json
import time
import mysql.connector
from flask import Flask, jsonify
from mysql.connector import Error

app = Flask(__name__)

# Database configuration
DB_CONFIG = {
    'host': os.environ.get('DB_HOST', '${db_endpoint}'),
    'database': os.environ.get('DB_NAME', '${db_name}'),
    'user': os.environ.get('DB_USER', '${db_username}'),
    'password': os.environ.get('DB_PASSWORD', ''),
    'port': 3306
}

@app.route('/health')
def health_check():
    """Health check endpoint for ALB"""
    return jsonify({
        'status': 'healthy',
        'timestamp': time.time(),
        'service': 'multi-tier-app'
    }), 200

@app.route('/')
def home():
    """Home page with basic app info"""
    return jsonify({
        'message': 'Multi-Tier Application',
        'version': '1.0.0',
        'tier': 'application',
        'timestamp': time.time()
    }), 200

@app.route('/db-test')
def db_test():
    """Test database connectivity"""
    try:
        connection = mysql.connector.connect(**DB_CONFIG)
        if connection.is_connected():
            cursor = connection.cursor()
            cursor.execute("SELECT VERSION()")
            db_version = cursor.fetchone()
            cursor.close()
            connection.close()
            return jsonify({
                'database_status': 'connected',
                'mysql_version': db_version[0],
                'timestamp': time.time()
            }), 200
    except Error as e:
        return jsonify({
            'database_status': 'error',
            'error': str(e),
            'timestamp': time.time()
        }), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=${app_port})
EOF

# Create Dockerfile
cat << 'EOF' > Dockerfile
FROM python:3.9-slim

WORKDIR /app

RUN pip install flask mysql-connector-python

COPY app.py .

EXPOSE ${app_port}

CMD ["python", "app.py"]
EOF

# Set environment variables
cat << EOF > .env
DB_HOST=${db_endpoint}
DB_NAME=${db_name}
DB_USER=${db_username}
DB_PASSWORD=$DB_PASSWORD
EOF

# Build and run the application
docker build -t multi-tier-app .
docker run -d \
  --name app \
  --restart unless-stopped \
  -p ${app_port}:${app_port} \
  --env-file .env \
  multi-tier-app

# Create systemd service for the application
cat << EOF > /etc/systemd/system/multi-tier-app.service
[Unit]
Description=Multi-Tier Application
After=docker.service
Requires=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/docker start app
ExecStop=/usr/bin/docker stop app

[Install]
WantedBy=multi-user.target
EOF

# Enable and start the service
systemctl enable multi-tier-app.service
systemctl start multi-tier-app.service

# Create CloudWatch agent configuration
cat << EOF > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
{
    "agent": {
        "metrics_collection_interval": 60,
        "run_as_user": "cwagent"
    },
    "metrics": {
        "namespace": "MultiTierApp/EC2",
        "metrics_collected": {
            "cpu": {
                "measurement": [
                    "cpu_usage_idle",
                    "cpu_usage_iowait",
                    "cpu_usage_user",
                    "cpu_usage_system"
                ],
                "metrics_collection_interval": 60
            },
            "disk": {
                "measurement": [
                    "used_percent"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "diskio": {
                "measurement": [
                    "io_time"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "mem": {
                "measurement": [
                    "mem_used_percent"
                ],
                "metrics_collection_interval": 60
            }
        }
    },
    "logs": {
        "logs_collected": {
            "files": {
                "collect_list": [
                    {
                        "file_path": "/var/log/messages",
                        "log_group_name": "/aws/ec2/multi-tier-app",
                        "log_stream_name": "{instance_id}/messages"
                    }
                ]
            }
        }
    }
}
EOF

# Start CloudWatch agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json \
  -s

echo "Application setup completed successfully"