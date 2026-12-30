"""Automated tests for secure QR ordering and local menu image uploads."""

import io
from PIL import Image

from app.repositories import menu_repo


def _make_png_bytes(width: int = 12, height: int = 12) -> bytes:
    buf = io.BytesIO()
    img = Image.new("RGB", (width, height), color=(200, 75, 40))
    img.save(buf, format="PNG")
    return buf.getvalue()


def test_qr_generate_resolve_table_order_and_deactivate(client, api_db, admin_headers, customer_headers):
    # Admin generates table QR
    gen = client.post(
        "/api/v1/admin/qr/generate",
        json={"qr_type": "table", "table_number": "12", "label": "Patio Table 12"},
        headers=admin_headers,
    )
    assert gen.status_code == 201, gen.text
    qr = gen.json()
    assert qr["token"].startswith("oyqr_")
    assert qr["table_number"] == "12"

    # PNG endpoint serves valid PNG
    img_resp = client.get(f"/api/v1/qr/{qr['token']}/image")
    assert img_resp.status_code == 200
    assert img_resp.headers["content-type"] == "image/png"
    assert img_resp.content[:8] == b"\x89PNG\r\n\x1a\n"

    # Resolve valid QR payload
    res = client.post("/api/v1/qr/resolve", json={"qr_payload": qr["qr_payload"]})
    assert res.status_code == 200
    assert res.json()["table_number"] == "12"
    assert res.json()["requires_table_confirmation"] is True
    assert res.json()["suggested_order_type"] == "dine_in"

    # Place order tied to scanned table QR
    burger_id = str(menu_repo.get_menu_with_inventory(search="Crispy Zinger Burger", db=api_db)[0]["_id"])
    order = client.post(
        "/api/v1/orders",
        json={
            "items": [{"menu_item_id": burger_id, "quantity": 1, "notes": "No mayo"}],
            "qr_token": qr["token"],
            "order_type": "dine_in",
            "notes": "Serve hot",
        },
        headers=customer_headers,
    )
    assert order.status_code == 201, order.text
    odata = order.json()
    assert odata["order_type"] == "dine_in"
    assert odata["table_number"] == "12"
    assert odata["items"][0]["notes"] == "No mayo"
    assert odata["notes"] == "Serve hot"

    # Invalid QR token
    assert client.post("/api/v1/qr/resolve", json={"qr_payload": "oyqr_does_not_exist_123"}).status_code == 404

    # Deactivate QR -> future resolve rejected
    deact = client.patch(f"/api/v1/admin/qr/{qr['id']}/deactivate", headers=admin_headers)
    assert deact.status_code == 200
    assert deact.json()["is_active"] is False
    assert client.post("/api/v1/qr/resolve", json={"qr_payload": qr["qr_payload"]}).status_code == 400


def test_menu_image_upload_validation_and_delete(client, admin_headers, customer_headers):
    png_data = _make_png_bytes()

    # Unauthorized upload rejected
    unauth = client.post(
        "/api/v1/admin/uploads/menu-image",
        files={"file": ("dish.png", png_data, "image/png")},
        headers=customer_headers,
    )
    assert unauth.status_code == 403

    # Invalid extension rejected
    bad_ext = client.post(
        "/api/v1/admin/uploads/menu-image",
        files={"file": ("shell.php", b"<?php echo 1;", "application/octet-stream")},
        headers=admin_headers,
    )
    assert bad_ext.status_code == 400

    # Spoofed magic bytes rejected
    spoof = client.post(
        "/api/v1/admin/uploads/menu-image",
        files={"file": ("fake.png", b"not-a-real-png-file", "image/png")},
        headers=admin_headers,
    )
    assert spoof.status_code == 400

    # Oversized file (>5MB) rejected
    big = client.post(
        "/api/v1/admin/uploads/menu-image",
        files={"file": ("big.png", b"0" * (5 * 1024 * 1024 + 10), "image/png")},
        headers=admin_headers,
    )
    assert big.status_code == 400

    # Valid PNG upload succeeds
    ok = client.post(
        "/api/v1/admin/uploads/menu-image",
        files={"file": ("zinger.png", png_data, "image/png")},
        headers=admin_headers,
    )
    assert ok.status_code == 201, ok.text
    meta = ok.json()
    assert meta["mime_type"] == "image/png"
    assert meta["image_url"].endswith(".png")
    assert meta["width"] == 12

    # Clean up uploaded image
    deleted = client.delete(f"/api/v1/admin/uploads/menu-image/{meta['id']}", headers=admin_headers)
    assert deleted.status_code == 200


def test_optional_3d_ar_model_upload_and_validation(client, admin_headers, customer_headers):
    # Minimal valid GLB header: magic "glTF" + version 2 + length 12
    glb_bytes = b"glTF" + (2).to_bytes(4, "little") + (12).to_bytes(4, "little")

    assert (
        client.post(
            "/api/v1/admin/uploads/menu-model",
            files={"file": ("dish.glb", glb_bytes, "model/gltf-binary")},
            headers=customer_headers,
        ).status_code
        == 403
    )

    assert (
        client.post(
            "/api/v1/admin/uploads/menu-model",
            files={"file": ("bad.glb", b"not-a-glb-file", "model/gltf-binary")},
            headers=admin_headers,
        ).status_code
        == 400
    )

    ok = client.post(
        "/api/v1/admin/uploads/menu-model",
        files={"file": ("burger.glb", glb_bytes, "model/gltf-binary")},
        headers=admin_headers,
    )
    assert ok.status_code == 201, ok.text
    model_meta = ok.json()
    assert model_meta["image_url"].endswith(".glb")
    assert model_meta["mime_type"] == "model/gltf-binary"

    # Cleanup
    assert (
        client.delete(f"/api/v1/admin/uploads/menu-model/{model_meta['id']}", headers=admin_headers).status_code
        == 200
    )
