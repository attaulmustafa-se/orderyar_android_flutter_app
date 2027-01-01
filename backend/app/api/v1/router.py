"""Central API v1 router aggregating all feature routers."""

from fastapi import APIRouter

from app.api.v1 import (
    activity,
    agent,
    auth,
    banners,
    cancellations,
    cart,
    categories,
    deals,
    feedback,
    health,
    inventory,
    menu,
    notifications,
    orders,
    payments,
    promo_video,
    qr,
    reports,
    settings,
    uploads,
    users,
    vouchers,
)

api_router = APIRouter()

api_router.include_router(health.router, tags=["Health"])
api_router.include_router(auth.router, prefix="/auth", tags=["Authentication"])
api_router.include_router(users.router, prefix="/users", tags=["Users"])
api_router.include_router(categories.router, prefix="/categories", tags=["Categories"])
api_router.include_router(menu.router, prefix="/menu", tags=["Menu Management"])
api_router.include_router(inventory.router, prefix="/inventory", tags=["Inventory"])
api_router.include_router(cart.router, prefix="/cart", tags=["Cart"])
# Register cancellation routes BEFORE `/orders/{order_ref}` so `/orders/my/cancellations` matches cleanly
api_router.include_router(cancellations.router, tags=["Cancellations"])
api_router.include_router(orders.router, prefix="/orders", tags=["Orders"])
api_router.include_router(vouchers.router, tags=["Vouchers"])
api_router.include_router(qr.router, tags=["QR Ordering"])
api_router.include_router(uploads.router, tags=["Uploads"])
api_router.include_router(reports.router, prefix="/reports", tags=["Sales Reports"])
api_router.include_router(agent.router, prefix="/agent", tags=["AI Ordering Agent"])
api_router.include_router(settings.router, prefix="/settings", tags=["Restaurant & Subscription"])
api_router.include_router(activity.router, tags=["Activity Log"])
api_router.include_router(feedback.router, tags=["Feedback & Ratings"])
api_router.include_router(banners.router, tags=["Hero Banners"])
api_router.include_router(deals.router, tags=["Exclusive Deals"])
api_router.include_router(payments.router, tags=["Payments"])
api_router.include_router(promo_video.router, tags=["Promo Video"])
api_router.include_router(notifications.router, tags=["Notifications"])
