"""
DeepSeek Anthropic-compatible API transformation config.
Extends AnthropicConfig with DeepSeek-specific authentication.
"""

from typing import TYPE_CHECKING, Dict, List, Optional, Union

import litellm
from litellm.llms.anthropic.chat.transformation import AnthropicConfig
from litellm.types.llms.openai import AllMessageValues
from litellm.types.router import GenericLiteLLMParams

if TYPE_CHECKING:
    pass


class DeepSeekAnthropicConfig(AnthropicConfig):
    """
    DeepSeek Anthropic-compatible configuration.

    Uses the same Anthropic Messages API format (x-api-key auth, request/response body)
    but points to DeepSeek's endpoint and authenticates with DEEPSEEK_API_KEY.

    Inherits all Anthropic transformation logic (request/response format, streaming,
    tool calling, thinking blocks, etc.) unchanged.
    """

    @property
    def custom_llm_provider(self) -> Optional[str]:
        return "deepseek_anthropic"

    def validate_environment(
        self,
        headers: dict,
        model: str,
        messages: List[AllMessageValues],
        optional_params: dict,
        litellm_params: Union[dict, GenericLiteLLMParams],
        api_key: Optional[str] = None,
        api_base: Optional[str] = None,
    ) -> Dict:
        """
        Validate environment using DEEPSEEK_API_KEY instead of ANTHROPIC_API_KEY.
        """
        from litellm.secret_managers.main import get_secret_str

        # Resolve DeepSeek API key instead of Anthropic
        api_key = api_key or get_secret_str("DEEPSEEK_API_KEY")
        if not api_key:
            raise litellm.AuthenticationError(
                message="Missing DeepSeek API Key - A call is being made to deepseek_anthropic but no key is set either in the environment variables or via params. Please set `DEEPSEEK_API_KEY` in your environment vars.",
                llm_provider="deepseek_anthropic",
                model=model,
            )

        # Delegate to parent validate_environment with resolved key
        # This reuses all Anthropic auth header logic (x-api-key, beta headers, etc.)
        return super().validate_environment(
            headers=headers,
            model=model,
            messages=messages,
            optional_params=optional_params,
            litellm_params=litellm_params,
            api_key=api_key,
            api_base=api_base,
        )
