import json
import logging
import os
import pymysql
import boto3
from datetime import datetime
from typing import Dict, Any
from botocore.exceptions import ClientError

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

def get_secret(secret_name: str, region_name: str) -> Dict[str, str]:
    """Retrieve database credentials from AWS Secrets Manager"""
    session = boto3.session.Session()
    client = session.client(
        service_name='secretsmanager',
        region_name=region_name
    )

    try:
        get_secret_value_response = client.get_secret_value(
            SecretId=secret_name
        )
        if 'SecretString' in get_secret_value_response:
            secret = get_secret_value_response['SecretString']
            return json.loads(secret)
        else:
            raise ValueError("No secret string found")
    except ClientError as e:
        logger.error(f"Error retrieving secret: {str(e)}")
        raise e

def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Insert validated IoT data to MariaDB
    """
    logger.info(f"Received event: {json.dumps(event)}")
    
    try:
        # Get environment variables
        secret_name = os.environ.get('SECRET_NAME', 'db_credentials')
        region_name = context.invoked_function_arn.split(':')[3]
        
        # Get database credentials
        credentials = get_secret(secret_name, region_name)
        
        # Extract original data from validation result
        original_data = event.get('originalData', event)
        
        # Connect to database
        connection = pymysql.connect(
            host=credentials['mysql_host'],
            user=credentials['mysql_db_user'],
            password=credentials['mysql_db_password'],
            database=credentials['mysql_db_name'],
            connect_timeout=5,
            autocommit=True
        )
        
        try:
            with connection.cursor() as cursor:
                # Prepare the insert statement
                insert_query = """
                INSERT INTO tbl_smart_motion_model_x 
                (device_id, ts, latitude, longitude, motion_detected, device_status) 
                VALUES (%s, %s, %s, %s, %s, %s)
                """
                
                # Execute the insert
                cursor.execute(insert_query, (
                    original_data.get('device_id'),
                    original_data.get('ts'),
                    original_data.get('latitude'),
                    original_data.get('longitude'),
                    original_data.get('motion_detected'),
                    original_data.get('device_status')
                ))
                
                # Get the inserted record ID
                record_id = cursor.lastrowid
                
                logger.info(f"Successfully inserted record with ID: {record_id}")
                
                return {
                    'success': True,
                    'record_id': record_id,
                    'message': 'Data successfully inserted to database'
                }
                
        finally:
            connection.close()
            
    except pymysql.MySQLError as e:
        logger.error(f"MySQL error: {str(e)}")
        return {
            'success': False,
            'error': f"Database error: {str(e)}",
            'message': 'Failed to insert data to database'
        }
    except Exception as e:
        logger.error(f"Unexpected error: {str(e)}")
        return {
            'success': False,
            'error': str(e),
            'message': 'Failed to insert data to database'
        }
