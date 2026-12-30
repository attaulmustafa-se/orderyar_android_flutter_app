"""AI ordering assistant REST routes (authenticated, tool-calling, confirmation-gated)."""

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, status
from pymongo.database import Database

from app.agent import orchestrator
from app.agent.gemini_client import AgentConfigurationError, AgentExternalAPIError
from app.core.deps import get_current_user, get_db
from app.models.agent import (
    AgentChatRequest,
    AgentChatResponse,
    AgentConfirmDraftRequest,
    AgentConfirmDraftResponse,
    AgentSessionResponse,
)

router = APIRouter()


@router.post("/chat", response_model=AgentChatResponse, status_code=status.HTTP_200_OK)
def chat_with_agent(
    payload: AgentChatRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> AgentChatResponse:
    """Send a natural-language request to the Gemini tool-calling ordering agent."""
    try:
        return orchestrator.run_agent_turn(
            message=payload.message,
            session_id=payload.session_id,
            language=payload.language.value if payload.language else None,
            order_type=payload.order_type,
            table_number=payload.table_number,
            current_user=current_user,
            db=db,
        )
    except (AgentConfigurationError, AgentExternalAPIError) as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc


@router.post(
    "/confirm-draft",
    response_model=AgentConfirmDraftResponse,
    status_code=status.HTTP_201_CREATED,
)
def confirm_draft(
    payload: AgentConfirmDraftRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> AgentConfirmDraftResponse:
    """Explicit confirmation gate: convert a server-saved draft into a real MongoDB order."""
    return orchestrator.confirm_order_draft(payload, current_user=current_user, db=db)


@router.get(
    "/sessions/{session_id}",
    response_model=AgentSessionResponse,
    status_code=status.HTTP_200_OK,
)
def get_session(
    session_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> AgentSessionResponse:
    """Retrieve conversation history and active draft for an owned agent session."""
    return orchestrator.get_session_state(session_id, current_user=current_user, db=db)


@router.delete("/sessions/{session_id}/draft", status_code=status.HTTP_200_OK)
def discard_draft(
    session_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Cancel and clear the active draft order awaiting confirmation."""
    return orchestrator.discard_draft(session_id, current_user=current_user, db=db)
