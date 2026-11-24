# Infraestructura

Nada de esta carpeta es necesario para el desarrollo local en Windows. Existe
para que la arquitectura no deba rehacerse al pasar a un servidor:

- `docker/Dockerfile.backend`: imagen reproducible del backend (CPU, MediaPipe).
- `docker-compose.yml`: backend + PostgreSQL opcional (`--profile postgres`).

Para una GPU en la nube se crea una variante basada en una imagen de NVIDIA
CUDA con PyTorch y `requirements-gpu.txt`. Ver `docs/05_escalabilidad_nube.md`.
