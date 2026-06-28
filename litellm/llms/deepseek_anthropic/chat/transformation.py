"""
DeepSeek Anthropic-compatible API transformation config.
Extends AnthropicConfig with DeepSeek-specific authentication.

DeepSeek's Anthropic-compatible API supports both x-api-key and
Authorization: Bearer authentication methods transparently.
This provider handles both internally for maximum compatibility.
"""

from typing import TYPE_CHECKING, Dict, List, Optional, Tuple, Union

import litellm
from litellm.llms.anthropic.chat.transformation import AnthropicConfig
from litellm.types.llms.anthropic import (
    AllAnthropicToolsValues,
    AnthropicMcpServerTool,
)
from litellm.types.llms.openai import AllMessageValues
from litellm.types.router import GenericLiteLLMParams

if TYPE_CHECKING:
    pass


class DeepSeekAnthropicConfig(AnthropicConfig):
    """
    DeepSeek Anthropic-compatible configuration.

    Uses the same Anthropic Messages API format (request/response body)
    but points to DeepSeek's endpoint and authenticates with DEEPSEEK_API_KEY.

    Inherits all Anthropic transformation logic (request/response format, streaming,
    tool calling, thinking blocks, etc.) unchanged.

    Authentication: automatically sets BOTH x-api-key and Authorization: Bearer
    headers for maximum compatibility with different clients and SDKs.
    DeepSeek accepts either format transparently.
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

        Sets both x-api-key and Authorization: Bearer headers so the provider
        works with any auth method the caller uses.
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
        headers = super().validate_environment(
            headers=headers,
            model=model,
            messages=messages,
            optional_params=optional_params,
            litellm_params=litellm_params,
            api_key=api_key,
            api_base=api_base,
        )

        # DeepSeek's Anthropic-compatible API accepts BOTH x-api-key AND
        # Authorization: Bearer. Set both for maximum compatibility —
        # regardless of which auth format the caller's client uses, DeepSeek
        # will accept the request.
        headers["Authorization"] = f"Bearer {api_key}"

        return headers

    def get_supported_openai_params(self, model: str) -> list:
        """
        Return supported OpenAI params for DeepSeek Anthropic-compatible API.

        Inherits from AnthropicConfig but removes ``response_format`` — DeepSeek's
        Anthropic-compatible API does not support structured output / JSON mode
        via ``response_format``.
        """
        params = super().get_supported_openai_params(model)
        if "response_format" in params:
            params.remove("response_format")
        return params

    def map_openai_params(
        self,
        non_default_params: dict,
        optional_params: dict,
        model: str,
        drop_params: bool,
    ) -> dict:
        """
        Map OpenAI params to DeepSeek Anthropic-compatible format.

        Strips ``response_format`` before delegating to the parent
        ``AnthropicConfig`` — DeepSeek's Anthropic-compatible API does not
        support structured output via ``response_format``.

        When ``drop_params`` is ``True`` the param is silently dropped;
        otherwise a ``BadRequestError`` is raised so callers know the param
        is unsupported.
        """
        if "response_format" in non_default_params:
            if drop_params:
                litellm.verbose_logger.warning(
                    "Dropping unsupported 'response_format' for deepseek_anthropic model=%s",
                    model,
                )
                non_default_params = {
                    k: v
                    for k, v in non_default_params.items()
                    if k != "response_format"
                }
            else:
                raise litellm.BadRequestError(
                    message=(
                        "'response_format' is not supported by the 'deepseek_anthropic' "
                        "provider. To auto-remove it, set `drop_params=True` or "
                        "configure `litellm.drop_params = True`."
                    ),
                    model=model,
                    llm_provider="deepseek_anthropic",
                )

        return super().map_openai_params(
            non_default_params, optional_params, model, drop_params
        )

    def _map_tools(
        self, tools: List
    ) -> Tuple[List[AllAnthropicToolsValues], List[AnthropicMcpServerTool]]:
        """
        Map tools to Anthropic format, then strip ``type="custom"``.

        DeepSeek's Anthropic-compatible API only recognises the tool types
        ``web_search_20250305`` and ``web_search_20260209`` — it does **not**
        have a ``custom`` variant.  Stripping the type field from function-
        calling tools avoids the 400 ``unknown variant `custom``` error
        without changing how the tools behave.
        """
        anthropic_tools, mcp_servers = super()._map_tools(tools)
        for tool in anthropic_tools:
            if tool.get("type") == "custom":
                tool.pop("type", None)
        return anthropic_tools, mcp_servers
