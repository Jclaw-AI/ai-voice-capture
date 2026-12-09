"""
Embedding service (OpenAI-compatible /embeddings).
For semantic search / RAG. Currently provides text embedding and a connectivity test.
"""
import httpx
import logging
from app.services.ai_config import embedding_config, ollama_root

logger = logging.getLogger(__name__)


class EmbeddingService:
    async def embed(self, text: str) -> list[float] | None:
        """Embed one text; returns None if not configured or on failure."""
        cfg = await embedding_config()
        if not cfg["api_key"]:
            logger.warning("No embedding API key configured")
            return None
        vectors = await self.embed_many([text], cfg)
        return vectors[0] if vectors else None

    async def embed_many(self, texts: list[str], cfg: dict | None = None) -> list[list[float]]:
        cfg = cfg or await embedding_config()
        if not cfg["api_key"]:
            return []
        headers = {
            "Authorization": f"Bearer {cfg['api_key']}",
            "Content-Type": "application/json",
        }
        async with httpx.AsyncClient(timeout=60.0) as client:
            if cfg["provider"] == "ollama":
                # Ollama native /api/embed: {model,input} -> {embeddings:[[...]]}
                url = f"{ollama_root(cfg['base_url'])}/api/embed"
                resp = await client.post(url, headers=headers,
                                         json={"model": cfg["model"], "input": texts})
                resp.raise_for_status()
                return resp.json().get("embeddings", [])
            else:
                # OpenAI-compatible /embeddings: {model,input} -> {data:[{embedding:[...]}]}
                url = f"{cfg['base_url']}/embeddings"
                resp = await client.post(url, headers=headers,
                                         json={"model": cfg["model"], "input": texts})
                resp.raise_for_status()
                return [item["embedding"] for item in resp.json().get("data", [])]


embedding_service = EmbeddingService()
