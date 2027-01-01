"""Application-wide constants for Orderyar."""

from enum import Enum


class CollectionName(str, Enum):
    """MongoDB collection names (single source of truth)."""

    USERS = "users"
    CATEGORIES = "categories"
    MENU_ITEMS = "menu_items"
    INVENTORY = "inventory"
    ORDERS = "orders"
    SUBSCRIPTIONS = "subscriptions"
    CANCELLATION_REQUESTS = "cancellation_requests"
    VOUCHERS = "vouchers"
    VOUCHER_REDEMPTIONS = "voucher_redemptions"
    QR_CODES = "qr_codes"
    UPLOADED_IMAGES = "uploaded_images"
    AUDIT_LOGS = "audit_logs"
    FEEDBACK = "feedback"
    HERO_BANNERS = "hero_banners"
    DEALS = "deals"
    REPORT_HISTORY = "report_history"
    ADMIN_REPORT_CHATS = "admin_report_chats"
    PROMO_VIDEOS = "promo_videos"
    NOTIFICATIONS = "notifications"


class UserRole(str, Enum):
    """Role values for access control."""

    CUSTOMER = "customer"
    ADMIN = "admin"


class LanguageCode(str, Enum):
    """Supported multilingual interface and AI assistant codes."""

    EN = "en"
    UR = "ur"
    ROMAN_UR = "roman_ur"


class OrderStatus(str, Enum):
    """Order lifecycle states (Cancelled is entered exclusively via admin approval)."""

    PENDING = "Pending"
    PREPARING = "Preparing"
    READY = "Ready"
    COMPLETED = "Completed"
    CANCELLED = "Cancelled"


VALID_ORDER_TRANSITIONS: dict[OrderStatus, set[OrderStatus]] = {
    OrderStatus.PENDING: {OrderStatus.PREPARING},
    OrderStatus.PREPARING: {OrderStatus.READY},
    OrderStatus.READY: {OrderStatus.COMPLETED},
    OrderStatus.COMPLETED: set(),
    OrderStatus.CANCELLED: set(),
}


class OrderType(str, Enum):
    """Fulfillment modes supported by Orderyar."""

    DINE_IN = "dine_in"
    TAKEAWAY = "takeaway"
    DELIVERY = "delivery"


class CancellationRequestStatus(str, Enum):
    """Customer cancellation request workflow states."""

    NO_REQUEST = "No Request"
    PENDING_APPROVAL = "Pending Approval"
    APPROVED = "Approved"
    REJECTED = "Rejected"


class VoucherType(str, Enum):
    """Supported discount voucher types."""

    PERCENTAGE = "percentage"
    FIXED_PKR = "fixed_pkr"
    FREE_DELIVERY = "free_delivery"


class PaymentStatus(str, Enum):
    """Simulated payment states (no real payment gateway in FYP scope)."""

    SIMULATED_UNPAID = "Simulated_Unpaid"
    SIMULATED_PAID = "Simulated_Paid"
    CASH_ON_PICKUP = "Cash_On_Pickup"


class OrderSource(str, Enum):
    """How the order was initiated."""

    CART = "cart"
    AI_AGENT = "ai_agent"
    QR = "qr"


class SubscriptionTier(str, Enum):
    """Illustrative B2B SaaS plans from the FYP proposal."""

    BASIC = "Basic"
    STANDARD = "Standard"
    PREMIUM = "Premium"


class SubscriptionStatus(str, Enum):
    """Simulated SaaS subscription states."""

    TRIAL = "trial"
    ACTIVE = "active"
    EXPIRED = "expired"


SUBSCRIPTION_PLANS: dict[SubscriptionTier, dict[str, object]] = {
    SubscriptionTier.BASIC: {
        "monthly_price_pkr": 5996.0,
        "features": {
            "digital_menu": True,
            "order_management": True,
            "order_tracking": True,
            "basic_reports": True,
            "ai_ordering_assistant": False,
            "smart_recommendations": False,
            "inventory_monitoring": False,
            "advanced_reports": False,
            "multi_branch_support": False,
        },
    },
    SubscriptionTier.STANDARD: {
        "monthly_price_pkr": 11996.0,
        "features": {
            "digital_menu": True,
            "order_management": True,
            "order_tracking": True,
            "basic_reports": True,
            "ai_ordering_assistant": True,
            "smart_recommendations": True,
            "inventory_monitoring": True,
            "advanced_reports": True,
            "multi_branch_support": False,
        },
    },
    SubscriptionTier.PREMIUM: {
        "monthly_price_pkr": 23996.0,
        "features": {
            "digital_menu": True,
            "order_management": True,
            "order_tracking": True,
            "basic_reports": True,
            "ai_ordering_assistant": True,
            "smart_recommendations": True,
            "inventory_monitoring": True,
            "advanced_reports": True,
            "multi_branch_support": True,
        },
    },
}

DEFAULT_RESTAURANT_KEY = "orderyar_main"
DEFAULT_RESTAURANT_NAME = "Orderyar Bistro — Islamabad"
DEFAULT_CURRENCY = "PKR"

CANCELLATION_PREDEFINED_REASONS: list[str] = [
    "Changed my mind",
    "Ordered by mistake",
    "Wrong items or quantity",
    "Taking too long",
    "Need to change order details",
    "Other",
]
