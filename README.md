# IoT Data Processing Pipeline

A serverless IoT data processing pipeline built with AWS services using Terraform for infrastructure as code.

## Architecture

- **Step Functions**: Orchestrates the data processing workflow
- **Lambda Functions**: Process and validate IoT sensor data
- **S3**: Stores processed IoT data with organized folder structure
- **MariaDB on EC2**: Stores validated sensor data in relational database
- **Secrets Manager**: Securely stores database credentials
- **VPC**: Isolated network environment with public/private subnets

## Features

- **Unique Resource Names**: All resources include random postfix to prevent naming conflicts
- **Data Validation**: Validates device ID, coordinates, timestamps, and sensor status
- **Parallel Processing**: Simultaneously stores data to S3 and database
- **Secure**: Database credentials stored in AWS Secrets Manager
- **Auto-cleanup**: S3 bucket configured for force destroy with all data

## Prerequisites

- Terraform >= 1.0
- AWS CLI configured with appropriate permissions
- Python 3.9+ (for Lambda functions)

## Quick Start

1. **Deploy Infrastructure**
   ```bash
   terraform init
   terraform apply
   ```

2. **Test the Pipeline**
   Use AWS Console to execute Step Functions with sample data:
   ```json
   {
     "device_id": "DEV1234567",
     "ts": "2025-01-15T14:30:00Z",
     "latitude": 37.7749,
     "longitude": -122.4194,
     "motion_detected": 1,
     "device_status": "active"
   }
   ```

3. **Clean Up**
   ```bash
   terraform destroy
   ```

## File Structure

```
IOT_project_v1/
├── main.tf                          # Main infrastructure resources
├── EC2_ssm.tf                       # VPC, EC2, and database setup
├── variables.tf                     # Input variables
├── step_functions_definition.json   # Step Functions workflow definition
├── lambda_functions/
│   ├── validate_data.py            # Data validation logic
│   ├── store_to_s3.py              # S3 storage logic
│   ├── insert_to_database.py       # Database insertion logic
│   └── *.zip                       # Lambda deployment packages
└── README.md                       # This file
```

## Data Flow

1. **Input**: IoT sensor data submitted to Step Functions
2. **Validation**: Lambda validates data format and values
3. **Parallel Processing**:
   - Store raw data to S3 (organized by date/hour)
   - Insert validated data to MariaDB
4. **Output**: Success/failure status with processing details

## Sample Data Formats

**Valid Input**:
```json
{
  "device_id": "DEV1234567",
  "ts": "2025-01-15T14:30:00Z",
  "latitude": 37.7749,
  "longitude": -122.4194,
  "motion_detected": 1,
  "device_status": "active"
}
```

**Validation Rules**:
- Device ID: Must start with 'DEV' followed by 7 digits
- Timestamp: ISO 8601 format
- Latitude: -90 to 90
- Longitude: -180 to 180
- Motion: 0 or 1
- Status: active, inactive, maintenance, error

## Database Schema

```sql
CREATE TABLE tbl_smart_motion_model_x (
  device_id varchar(10) NOT NULL,
  ts timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  latitude DECIMAL(17,14) DEFAULT NULL,
  longitude DECIMAL(17,14) DEFAULT NULL,
  motion_detected tinyint(1),
  device_status varchar(20) NOT NULL
);
```

## Outputs

After deployment, Terraform provides:
- Step Functions ARN and name
- S3 bucket name
- Lambda function ARNs
- EC2 instance public IP

## Security

- Lambda functions use IAM roles with minimal required permissions
- Database credentials stored in AWS Secrets Manager
- VPC with private subnets for database access
- S3 bucket with server-side encryption

## Cost Optimization

- Uses t2.micro EC2 instance (free tier eligible)
- Lambda functions with minimal memory allocation
- S3 with standard storage class
- All resources tagged for cost tracking