import asyncio
from fastapi import FastAPI

app = FastAPI()

@app.get("/")
async def root():
    await asyncio.sleep(0.1)  # 100ms delay
    return {"status": "ok"}
