# ===========================================
# IoT Data Processing Pipeline with Step Functions
# ===========================================

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}


# ===========================================
# Data Sources
# ===========================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ===========================================
# S3 Bucket for Data Storage
# ===========================================

resource "aws_s3_bucket" "iot_data_bucket" {
  bucket        = "${data.aws_caller_identity.current.account_id}-iot-data-bucket-${random_id.postfix.hex}"
  force_destroy = true

  tags = {
    Name        = "IoT Data Storage"
    Environment = "POC"
    Purpose     = "IoT sensor data storage"
  }
}

resource "aws_s3_bucket_versioning" "iot_data_bucket_versioning" {
  bucket = aws_s3_bucket.iot_data_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "iot_data_bucket_encryption" {
  bucket = aws_s3_bucket.iot_data_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ===========================================
# IAM Roles and Policies
# ===========================================

# Step Functions Execution Role
resource "aws_iam_role" "step_functions_execution_role" {
  name = "iot-step-functions-execution-role-${random_id.postfix.hex}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "states.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "IoT Step Functions Execution Role"
  }
}

# Lambda Execution Role
resource "aws_iam_role" "lambda_execution_role" {
  name = "iot-lambda-execution-role-${random_id.postfix.hex}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "IoT Lambda Execution Role"
  }
}

# Attach basic Lambda execution policy
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Attach VPC access policy for Lambda
resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# S3 Access Policy for Lambda
resource "aws_iam_policy" "s3_access_policy" {
  name        = "iot-s3-access-policy-${random_id.postfix.hex}"
  description = "Policy for Lambda to access S3 bucket"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:PutObjectAcl",
          "s3:GetObject"
        ]
        Resource = "${aws_s3_bucket.iot_data_bucket.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ListBucket"
        ]
        Resource = aws_s3_bucket.iot_data_bucket.arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_s3_access" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.s3_access_policy.arn
}

# Secrets Manager Access Policy for Lambda
resource "aws_iam_policy" "secrets_manager_policy" {
  name        = "iot-secrets-manager-policy-${random_id.postfix.hex}"
  description = "Policy for Lambda to access Secrets Manager"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = aws_secretsmanager_secret.db_secret.arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_secrets_manager" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = aws_iam_policy.secrets_manager_policy.arn
}

# Step Functions Lambda Invoke Policy
resource "aws_iam_policy" "step_functions_lambda_policy" {
  name        = "iot-step-functions-lambda-policy-${random_id.postfix.hex}"
  description = "Policy for Step Functions to invoke Lambda functions"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "lambda:InvokeFunction"
        ]
        Resource = [
          aws_lambda_function.validate_data.arn,
          aws_lambda_function.store_to_s3.arn,
          aws_lambda_function.insert_to_database.arn
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "step_functions_lambda_access" {
  role       = aws_iam_role.step_functions_execution_role.name
  policy_arn = aws_iam_policy.step_functions_lambda_policy.arn
}

# ===========================================
# Lambda Functions
# ===========================================

# Lambda deployment packages are pre-created
locals {
  validate_data_zip_path     = "${path.module}/lambda_functions/validate_data.zip"
  store_to_s3_zip_path      = "${path.module}/lambda_functions/store_to_s3.zip"
  insert_to_database_zip_path = "${path.module}/lambda_functions/insert_to_database.zip"
}

# Validation Lambda Function
resource "aws_lambda_function" "validate_data" {
  filename         = local.validate_data_zip_path
  function_name    = "iot-validate-data-${random_id.postfix.hex}"
  role            = aws_iam_role.lambda_execution_role.arn
  handler         = "validate_data.lambda_handler"
  source_code_hash = filebase64sha256(local.validate_data_zip_path)
  runtime         = "python3.9"
  timeout         = 30

  environment {
    variables = {
      LOG_LEVEL = "INFO"
    }
  }

  tags = {
    Name = "IoT Data Validation Function"
  }
}

# S3 Storage Lambda Function
resource "aws_lambda_function" "store_to_s3" {
  filename         = local.store_to_s3_zip_path
  function_name    = "iot-store-to-s3-${random_id.postfix.hex}"
  role            = aws_iam_role.lambda_execution_role.arn
  handler         = "store_to_s3.lambda_handler"
  source_code_hash = filebase64sha256(local.store_to_s3_zip_path)
  runtime         = "python3.9"
  timeout         = 30

  environment {
    variables = {
      S3_BUCKET = aws_s3_bucket.iot_data_bucket.bucket
      LOG_LEVEL = "INFO"
    }
  }

  tags = {
    Name = "IoT S3 Storage Function"
  }
}

# Database Insert Lambda Function
resource "aws_lambda_function" "insert_to_database" {
  filename         = local.insert_to_database_zip_path
  function_name    = "iot-insert-to-database-${random_id.postfix.hex}"
  role            = aws_iam_role.lambda_execution_role.arn
  handler         = "insert_to_database.lambda_handler"
  source_code_hash = filebase64sha256(local.insert_to_database_zip_path)
  runtime         = "python3.9"
  timeout         = 30
  vpc_config {
    subnet_ids         = [aws_subnet.private_subnet.id]
    security_group_ids = [aws_security_group.lambda_sg.id]
  }

  environment {
    variables = {
      SECRET_NAME = aws_secretsmanager_secret.db_secret.name
      LOG_LEVEL   = "INFO"
    }
  }

  tags = {
    Name = "IoT Database Insert Function"
  }
}

# ===========================================
# Step Functions State Machine
# ===========================================

# Read and process the state machine definition
locals {
  step_functions_definition = templatefile("${path.module}/step_functions_definition.json", {
    validate_lambda_function_name = aws_lambda_function.validate_data.function_name
    s3_lambda_function_name      = aws_lambda_function.store_to_s3.function_name
    db_lambda_function_name      = aws_lambda_function.insert_to_database.function_name
  })
}

resource "aws_sfn_state_machine" "iot_data_pipeline" {
  name     = "iot-data-processing-pipeline-${random_id.postfix.hex}"
  role_arn = aws_iam_role.step_functions_execution_role.arn

  definition = local.step_functions_definition

  tags = {
    Name = "IoT Data Processing Pipeline"
  }
}

# ===========================================
# Security Group for Lambda (VPC access)
# ===========================================

resource "aws_security_group" "lambda_sg" {
  name        = "iot-lambda-security-group-${random_id.postfix.hex}"
  description = "Security group for Lambda functions accessing VPC resources"
  vpc_id      = aws_vpc.main.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "IoT Lambda Security Group"
  }
}

# ===========================================
# Outputs
# ===========================================

output "step_functions_arn" {
  description = "ARN of the Step Functions state machine"
  value       = aws_sfn_state_machine.iot_data_pipeline.arn
}

output "step_functions_name" {
  description = "Name of the Step Functions state machine"
  value       = aws_sfn_state_machine.iot_data_pipeline.name
}

output "s3_bucket_name" {
  description = "Name of the S3 bucket for data storage"
  value       = aws_s3_bucket.iot_data_bucket.bucket
}

output "lambda_functions" {
  description = "Lambda function ARNs"
  value = {
    validate_data     = aws_lambda_function.validate_data.arn
    store_to_s3      = aws_lambda_function.store_to_s3.arn
    insert_to_database = aws_lambda_function.insert_to_database.arn
  }
}

output "ec2_instance_ip" {
  description = "Public IP of the EC2 instance with MariaDB"
  value       = aws_instance.ec2.public_ip
}
