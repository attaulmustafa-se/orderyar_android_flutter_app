"""Google Gemini API client wrapper reading credentials strictly from environment config."""

from google import genai

from app.core.config import settings
from app.utils.exceptions import OrderyarError


class AgentConfigurationError(OrderyarError):
    """Raised when the Gemini API key is missing or invalid."""


class AgentExternalAPIError(OrderyarError):
    """Raised when the Gemini API call fails or times out."""


def get_gemini_client() -> genai.Client:
    """Create a Google GenAI client using GEMINI_API_KEY from environment settings."""
    api_key = (settings.gemini_api_key or "").strip()
    if not api_key or api_key == "your-gemini-api-key-here":
        raise AgentConfigurationError(
            "GEMINI_API_KEY is not configured. Set it in backend/.env to enable live AI responses."
        )
    return genai.Client(api_key=api_key)
