provider "aws" {
  region = "us-east-1"  # Change if you prefer another region
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

# 1. The "Juicy" IAM Role (The Target)
# We will steal the credentials for this role.
resource "aws_iam_role" "victim_role" {
  name = "simulation-ec2-victim-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      },
    ]
  })
}

# Attach a policy to make the credentials valid for something
# (e.g., ReadOnly S3 access)
resource "aws_iam_role_policy_attachment" "victim_attach" {
  role       = aws_iam_role.victim_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

# 2. Instance Profile (Passes the role to the EC2)
resource "aws_iam_instance_profile" "victim_profile" {
  name = "simulation-victim-profile"
  role = aws_iam_role.victim_role.name
}

# 3. Security Group (Allow SSH)
resource "aws_security_group" "victim_sg" {
  name        = "victim-sg"
  description = "Allow SSH for simulation"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # In a real test, restrict this to your IP
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 4. The Victim EC2 Instance
resource "aws_instance" "victim_server" {
  ami           = data.aws_ami.amazon_linux.id # Amazon Linux 2 (US-EAST-1) - Update if region changes
  instance_type = "t3.micro"
  
  iam_instance_profile = aws_iam_instance_profile.victim_profile.name
  vpc_security_group_ids = [aws_security_group.victim_sg.id]
  key_name = "my-key-pair" # <--- REPLACE WITH YOUR AWS KEY PAIR NAME

  tags = {
    Name = "Target-Instance-IMDS"
  }
  
  # Ensure IMDS is enabled (It is by default, but explicit is good)
  metadata_options {
    http_tokens = "required" # 'optional' allows IMDSv1 (easier to demo), 'required' forces IMDSv2
  }
}

output "instance_public_ip" {
  value = aws_instance.victim_server.public_ip
}