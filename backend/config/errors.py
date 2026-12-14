from rest_framework.views import exception_handler


def envelope_exception_handler(exc, context):
    """Consistent error envelope: {"error": {"code", "message", "details"}}."""
    response = exception_handler(exc, context)
    if response is not None:
        data = response.data
        message = data.get("detail") if isinstance(data, dict) and "detail" in data else "Invalid request"
        response.data = {"error": {
            "code": getattr(exc, "default_code", "error"),
            "message": str(message),
            "details": data if not (isinstance(data, dict) and set(data) == {"detail"}) else None,
        }}
    return response
