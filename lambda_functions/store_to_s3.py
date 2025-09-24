import json
import logging
import os
import boto3
from datetime import datetime
from typing import Dict, Any

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Initialize S3 client
s3_client = boto3.client('s3')

def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Store validated IoT data to S3
    """
    logger.info(f"Received event: {json.dumps(event)}")
    
    try:
        # Get S3 bucket name from environment variable
        bucket_name = os.environ.get('S3_BUCKET')
        
        # Extract original data from validation result
        original_data = event.get('originalData', event)
        
        # Create S3 key with timestamp and device ID
        device_id = original_data.get('device_id', 'unknown')
        timestamp = original_data.get('ts', datetime.utcnow().isoformat())
        
        # Format timestamp for S3 key (YYYY/MM/DD/HH)
        dt = datetime.fromisoformat(timestamp.replace('Z', '+00:00'))
        s3_key = f"iot-data/{dt.year:04d}/{dt.month:02d}/{dt.day:02d}/{dt.hour:02d}/{device_id}_{timestamp.replace(':', '-')}.json"
        
        # Prepare data for storage
        data_to_store = {
            'device_id': original_data.get('device_id'),
            'timestamp': original_data.get('ts'),
            'latitude': original_data.get('latitude'),
            'longitude': original_data.get('longitude'),
            'motion_detected': original_data.get('motion_detected'),
            'device_status': original_data.get('device_status'),
            'stored_at': datetime.utcnow().isoformat() + 'Z',
            'source': 'step_functions_pipeline'
        }
        
        # Store data to S3
        s3_client.put_object(
            Bucket=bucket_name,
            Key=s3_key,
            Body=json.dumps(data_to_store, indent=2),
            ContentType='application/json',
            Metadata={
                'device_id': device_id,
                'timestamp': timestamp,
                'motion_detected': str(original_data.get('motion_detected', 0))
            }
        )
        
        logger.info(f"Successfully stored data to S3: s3://{bucket_name}/{s3_key}")
        
        return {
            'success': True,
            'bucket': bucket_name,
            'key': s3_key,
            'message': 'Data successfully stored to S3'
        }
        
    except Exception as e:
        logger.error(f"Error storing data to S3: {str(e)}")
        return {
            'success': False,
            'error': str(e),
            'message': 'Failed to store data to S3'
        }
