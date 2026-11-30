from fastapi import FastAPI, HTTPException, status
from app.models import Product, ProductCreate
import os

# Env variables
APP_ENV = os.getenv("APP_ENV", "development")
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
COMMIT_SHA = os.getenv("COMMIT_SHA", "local")


app = FastAPI(
    title="Product Inventory API",
    description="Inventory management API for the CI/CD final project",
    version=APP_VERSION
)

products: dict[int, Product] = {}
next_id = 1

@app.get("/")
def root():
    return{
        "message": "Welcome to the Product Inventory API"
    }

@app.get("/health")
def health_cheack():
    return{
        "status": "healthy"
    }

@app.get("/version")
def get_version():
    return{
        "version": APP_VERSION,
        "environment": APP_ENV, 
        "commit": COMMIT_SHA
    }

@app.get("/products", response_model=list[Product])
def get_products():
    return list(products.values())

@app.post("/products", response_model=Product, status_code=status.HTTP_201_CREATED)
def create_product(product: ProductCreate):
    global next_id

    new_product = Product(
        id=next_id,
        **product.model_dump()
    )

    products[next_id] = new_product
    next_id += 1

    return new_product

@app.get("/products/{product_id}", response_model=Product, responses={404:{"description": "Product not found"}})
def get_product(product_id: int):
    if product_id not in products:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Product not found"
        )

    return products[product_id]

@app.delete("/products/{product_id}", status_code=status.HTTP_204_NO_CONTENT, responses={404:{"description": "Product not found"}})
def delete_product(product_id: int):
    if product_id not in products:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Product not found"
        )

    del products[product_id]