"""Domain-specific exception classes for Orderyar."""


class OrderyarError(Exception):
    """Base exception for application errors."""


class NotFoundError(OrderyarError):
    """Raised when a requested MongoDB document does not exist."""


class ConflictError(OrderyarError):
    """Raised when a unique constraint or state conflict occurs."""


class ValidationError(OrderyarError):
    """Raised when input or domain validation fails."""


class InsufficientStockError(OrderyarError):
    """Raised when requested quantity exceeds available inventory stock."""

    def __init__(
        self,
        message: str,
        menu_item_id: str | None = None,
        requested: int | None = None,
        available: int | None = None,
    ) -> None:
        super().__init__(message)
        self.menu_item_id = menu_item_id
        self.requested = requested
        self.available = available
