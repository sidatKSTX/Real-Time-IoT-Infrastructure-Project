import json
import logging
from datetime import datetime
from typing import Dict, Any

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

def validate_device_id(device_id: str) -> bool:
    """Validate device ID format"""
    if not device_id or not isinstance(device_id, str):
        return False
    # Check if device ID starts with 'DEV' and has 7 digits
    return device_id.startswith('DEV') and len(device_id) == 10 and device_id[3:].isdigit()

def validate_timestamp(ts: str) -> bool:
    """Validate timestamp format (ISO 8601)"""
    try:
        datetime.fromisoformat(ts.replace('Z', '+00:00'))
        return True
    except (ValueError, TypeError):
        return False

def validate_coordinates(latitude: float, longitude: float) -> bool:
    """Validate latitude and longitude values"""
    try:
        lat = float(latitude)
        lon = float(longitude)
        return -90 <= lat <= 90 and -180 <= lon <= 180
    except (ValueError, TypeError):
        return False

def validate_motion_detected(motion_detected: int) -> bool:
    """Validate motion detected value (0 or 1)"""
    return motion_detected in [0, 1]

def validate_device_status(device_status: str) -> bool:
    """Validate device status"""
    valid_statuses = ['active', 'inactive', 'maintenance', 'error']
    return device_status in valid_statuses

def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Validate IoT sensor data
    Expected input format:
    {
        "device_id": "DEV1234567",
        "ts": "2025-02-12T14:30:00Z",
        "latitude": 37.77492900000000,
        "longitude": -122.41941600000000,
        "motion_detected": 1,
        "device_status": "active"
    }
    """
    logger.info(f"Received event: {json.dumps(event)}")
    
    try:
        # Extract fields from event
        device_id = event.get('device_id')
        ts = event.get('ts')
        latitude = event.get('latitude')
        longitude = event.get('longitude')
        motion_detected = event.get('motion_detected')
        device_status = event.get('device_status')
        
        # Perform validations
        validations = {
            'device_id': validate_device_id(device_id),
            'timestamp': validate_timestamp(ts),
            'coordinates': validate_coordinates(latitude, longitude),
            'motion_detected': validate_motion_detected(motion_detected),
            'device_status': validate_device_status(device_status)
        }
        
        # Check if all validations pass
        is_valid = all(validations.values())
        
        # Prepare response
        response = {
            'isValid': is_valid,
            'validations': validations,
            'originalData': event,
            'processedAt': datetime.utcnow().isoformat() + 'Z'
        }
        
        if not is_valid:
            failed_validations = [k for k, v in validations.items() if not v]
            response['errors'] = f"Validation failed for: {', '.join(failed_validations)}"
            logger.warning(f"Validation failed: {failed_validations}")
        else:
            logger.info("All validations passed")
        
        return response
        
    except Exception as e:
        logger.error(f"Error during validation: {str(e)}")
        return {
            'isValid': False,
            'error': str(e),
            'originalData': event
        }
