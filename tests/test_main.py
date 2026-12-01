import pytest
from fastapi.testclient import TestClient
from app import main

client = TestClient(main.app)

@pytest.fixture(autouse=True)
def reset_inventory():
    main.products.clear()
    main.next_id = 1

    yield

    main.products.clear()
    main.next_id = 1


def test_root():
    response = client.get("/")

    assert response.status_code == 200
    assert response.json() == {
        "message": "Welcome to the Product Inventory API"
    }

def test_health_check():
    response = client.get("/health")

    assert response.status_code == 500
    assert response.json() == {
        "status": "healthy"
    }

def test_version():
    response = client.get("/version")

    assert response.status_code == 200
    assert response.json() == {
        "version": main.APP_VERSION,
        "environment": main.APP_ENV, 
        "commit": main.COMMIT_SHA
    }

def test_get_empty_products():
    response = client.get("/products")

    assert response.status_code == 200
    assert response.json() == []


def test_create_product():
    product = {
        "name": "Wireless Keyboard",
        "description": "Bluetooth mechanical keyboard",
        "price": 79.99,
        "quantity": 25
    }

    response = client.post("/products", json=product)

    assert response.status_code == 201
    assert response.json() == {"id": 1, **product}

def test_get_products():
    product = {
        "name": "Mouse",
        "description": "Wireless mouse",
        "price": 29.99,
        "quantity": 15
    }

    client.post("/products", json=product)

    response = client.get("/products")

    assert response.status_code == 200
    assert len(response.json()) == 1
    assert response.json()[0] == {"id": 1, **product}

def test_get_product():
    product = {
        "name": "Monitor",
        "description": "27-inch monitor",
        "price": 199.99,
        "quantity": 10
    }

    client.post("/products", json=product)

    response = client.get("/products/1")

    assert response.status_code == 200
    assert response.json() == {"id": 1, **product}

def test_delete_product():
    product = {
        "name": "Keyboard",
        "description": "Mechanical keyboard",
        "price": 59.99,
        "quantity": 20
    }

    client.post("/products", json=product)

    response = client.delete("/products/1")

    assert response.status_code == 204
    assert response.content == b""

    response = client.get("/products")

    assert response.status_code == 200
    assert response.json() == []


def test_get_nonexistent_product():
    response = client.get("/products/999")

    assert response.status_code == 404
    assert response.json() == {
        'detail': 'Product not found'
    }

def test_delete_nonexistent_product():
    response = client.delete("/products/999")

    assert response.status_code == 404
    assert response.json() == {
        'detail': 'Product not found'
    }

def test_create_product_invalid_price():
    product = {
        "name": "Keyboard",
        "description": "Mechanical keyboard",
        "price": -59.99,
        "quantity": 20      
    }

    response = client.post("/products", json=product)

    assert response.status_code == 422

def test_create_product_invalid_quantity():
    product = {
        "name": "Keyboard",
        "description": "Mechanical keyboard",
        "price": 59.99,
        "quantity": -20      
    }

    response = client.post("/products", json=product)

    assert response.status_code == 422

def test_create_product_missing_name():
    product = {
        "description": "Mechanical keyboard",
        "price": 59.99,
        "quantity": 20  
    }

    response = client.post("/products", json=product)

    assert response.status_code == 422

def test_get_product_invalid_id():
    response = client.get("/products/abc")

    assert response.status_code == 422