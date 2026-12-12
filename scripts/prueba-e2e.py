#!/usr/bin/env python3
"""Prueba funcional de la entrega. Usa datos de demostracion."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import argparse
import json
import os
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def pedir(base, method, path, payload=None, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = json.dumps(payload).encode() if payload is not None else None
    request = Request(base + path, data=data, method=method, headers=headers)
    try:
        with urlopen(request, timeout=20) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else None
    except HTTPError as error:
        return error.code, None


def verificar(response, codigo):
    status, datos = response
    if status != codigo:
        raise AssertionError(f"Se esperaba HTTP {codigo}, se obtuvo {status}")
    return datos


def esperar(cloud, base, denuncia, token, terminal):
    ruta = f"/api/v1/denuncias/folio/{denuncia['folio']}"
    if not cloud:
        verificar(pedir(base, "POST", f"/api/v1/procesador/denuncias/{denuncia['id']}"), 200)
    for _ in range(56):
        actual = verificar(pedir(base, "GET", ruta, token=token), 200)
        if actual["estado"] == terminal:
            print(f"{actual['folio']}: RECIBIDA -> {terminal}")
            return actual
        if actual["estado"] not in {"RECIBIDA", "PENDIENTE_TALLER"}:
            raise AssertionError(f"{actual['folio']}: estado inesperado {actual['estado']}")
        time.sleep(2)
    raise AssertionError(f"Tiempo agotado para {denuncia['folio']}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--gateway", help="URL del API Gateway. Sin URL se prueba Docker Compose local.")
    parser.add_argument("--solo-carga", action="store_true", help="Verifica salud durante una prueba de carga.")
    parser.add_argument("--muestras", type=int, default=60, help="Cantidad de peticiones de la prueba de carga.")
    args = parser.parse_args()
    cloud = bool(args.gateway)
    gateway = args.gateway.rstrip("/") if cloud else None
    auth = gateway or "http://127.0.0.1:8081"
    denuncias = gateway or "http://127.0.0.1:8083"
    if args.solo_carga:
        if not cloud:
            parser.error("--solo-carga requiere --gateway")
        with ThreadPoolExecutor(max_workers=2) as pool:
            def leer_salud(_):
                verificar(pedir(gateway, "GET", "/health"), 200)
                time.sleep(1)
            list(pool.map(leer_salud, range(args.muestras)))
        print(f"{args.muestras} peticiones de salud con concurrencia 2 respondieron HTTP 200")
        return

    if cloud:
        salud = verificar(pedir(gateway, "GET", "/health"), 200)
        assert len(salud["servicios"]) == 4 and set(salud["servicios"].values()) == {"UP"}
        verificar(pedir(gateway, "GET", "/api/v1/denuncias"), 401)
        password = os.environ["DEMO_PASSWORD"]
    else:
        for puerto in range(8081, 8085):
            status = verificar(pedir(f"http://127.0.0.1:{puerto}", "GET", "/actuator/health"), 200)
            assert status["status"] == "UP"
        password = "Clave123"
    token = verificar(pedir(auth, "POST", "/api/v1/auth/login", {
        "email": "juan.perez@mail.cl", "password": password,
    }), 200)["token"]

    datos = {
        "rutAsegurado": "12345678-9",
        "numeroPoliza": "POL-1001",
        "patente": "ABCD12",
        "fechaSiniestro": (datetime.now(timezone.utc) - timedelta(days=1)).replace(
            tzinfo=None, microsecond=0).isoformat(),
        "lugar": "Lugar de prueba",
        "comuna": "Santiago",
        "descripcion": "Denuncia creada por la prueba funcional EV3",
    }
    if cloud:
        ajeno = dict(datos, rutAsegurado="11111111-1")
        verificar(pedir(denuncias, "POST", "/api/v1/denuncias", ajeno, token), 403)
    aceptada = verificar(pedir(denuncias, "POST", "/api/v1/denuncias", datos, token), 201)
    assert aceptada["estado"] == "RECIBIDA"
    rechazada = verificar(pedir(denuncias, "POST", "/api/v1/denuncias",
                               dict(datos, numeroPoliza="NO-EXISTE"), token), 201)
    assert rechazada["estado"] == "RECIBIDA"
    # la poliza existe y esta vigente, pero no cubre el siniestro
    otro_vehiculo = verificar(pedir(denuncias, "POST", "/api/v1/denuncias",
                                    dict(datos, patente="ZZZZ99"), token), 201)
    fuera_vigencia = verificar(pedir(denuncias, "POST", "/api/v1/denuncias",
                                     dict(datos, fechaSiniestro="2024-06-01T10:00:00"), token), 201)
    resultado = esperar(cloud, denuncias, aceptada, token, "TALLER_ASIGNADO")
    assert resultado["tallerId"] and resultado["asignacionId"]
    admin = verificar(pedir(auth, "POST", "/api/v1/auth/login", {
        "email": "admin@siniestrofacil.cl", "password": password if cloud else "Admin123",
    }), 200)["token"]
    talleres = gateway or "http://127.0.0.1:8084"
    asignacion = f"/api/v1/asignaciones/{resultado['asignacionId']}"
    verificar(pedir(talleres, "PUT", asignacion + "/recepcion", token=admin), 200)
    verificar(pedir(talleres, "PUT", asignacion + "/finalizar", token=admin), 200)
    esperar(cloud, denuncias, rechazada, token, "RECHAZADA")
    for denuncia, motivo in ((otro_vehiculo, "no cubre el vehiculo"), (fuera_vigencia, "no estaba vigente")):
        final = esperar(cloud, denuncias, denuncia, token, "RECHAZADA")
        assert motivo in final["detalleEstado"], final["detalleEstado"]
        print(f"  motivo: {final['detalleEstado']}")
    if cloud:
        verificar(pedir(gateway, "POST", f"/api/v1/procesador/denuncias/{aceptada['id']}",
                        token=token), 404)


if __name__ == "__main__":
    main()
