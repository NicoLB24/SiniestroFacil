"""Entrada HTTPS y consumidor SQS para los microservicios privados de Swarm."""
from concurrent.futures import ThreadPoolExecutor
import base64
import http.client
import json
import logging
import os
import re
from urllib.parse import urlencode, urlsplit

LOG = logging.getLogger()
LOG.setLevel(logging.INFO)
API_PATH = re.compile(r"/api/v1/(auth|usuarios|roles|polizas|denuncias|talleres|asignaciones)(?:/[A-Za-z0-9_-]+)*")
FOLIO = re.compile(r"SF-[0-9]{8}-[A-F0-9]{8}")
SALUD = ("auth", "polizas", "denuncias", "talleres")


def backend(method, path, body=None, headers=None):
    upstream = urlsplit(os.environ["ROUTER_URL"])
    conn = http.client.HTTPConnection(upstream.hostname, upstream.port, timeout=10)
    try:
        conn.request(method, path, body=body, headers=headers or {})
        response = conn.getresponse()
        return response.status, response.read(), dict(response.getheaders())
    finally:
        conn.close()


def responder(codigo, datos):
    return {
        "statusCode": codigo,
        "headers": {"content-type": "application/json; charset=utf-8"},
        "body": json.dumps(datos, ensure_ascii=False),
    }


def authorizer(event, _context):
    token = event.get("headers", {}).get("authorization", "")
    if not token.startswith("Bearer "):
        return {"isAuthorized": False}
    try:
        status, body, _ = backend("GET", "/api/v1/auth/validar", headers={"Authorization": token})
        if status != 200:
            return {"isAuthorized": False}
        identity = json.loads(body)
        if identity.get("valido") is not True or identity.get("rol") not in {"ADMIN", "ASEGURADO", "TALLER"}:
            return {"isAuthorized": False}
        return {"isAuthorized": True, "context": {
            "rol": identity["rol"], "rut": identity.get("rut") or "",
            "tallerId": str(identity.get("tallerId") or ""),
        }}
    except (OSError, ValueError, http.client.HTTPException):
        LOG.warning("No se pudo contactar al servicio de identidad")
        return {"isAuthorized": False}


def salud(servicio):
    try:
        codigo, cuerpo, _ = backend("GET", f"/ready/{servicio}")
        return codigo == 200 and json.loads(cuerpo).get("status") == "UP"
    except (OSError, ValueError, http.client.HTTPException):
        return False


def permitido(rol, identidad, metodo, ruta):
    if rol == "ADMIN":
        return (metodo, ruta) != ("POST", "/api/v1/asignaciones")
    if rol == "ASEGURADO":
        return (metodo == "POST" and ruta == "/api/v1/denuncias") or (
            metodo == "GET" and re.fullmatch(r"/api/v1/denuncias/folio/[^/]+", ruta) is not None
        )
    if rol == "TALLER" and identidad.get("tallerId"):
        return metodo == "GET" and ruta == f"/api/v1/talleres/{identidad['tallerId']}/denuncias"
    return False


def proxy(event, _context):
    contexto = event["requestContext"]
    metodo = contexto["http"]["method"]
    ruta = event["rawPath"]
    if metodo == "GET" and ruta == "/health":
        with ThreadPoolExecutor(max_workers=4) as pool:
            checks = dict(zip(SALUD, pool.map(salud, SALUD)))
        ok = all(checks.values())
        return responder(200 if ok else 503, {
            "status": "UP" if ok else "DOWN",
            "servicios": {key: "UP" if value else "DOWN" for key, value in checks.items()},
        })

    if not API_PATH.fullmatch(ruta):
        return responder(404, {"mensaje": "Ruta no publicada"})
    identidad = contexto.get("authorizer", {}).get("lambda", {})
    rol = identidad.get("rol")
    login = metodo == "POST" and ruta == "/api/v1/auth/login"
    if not login and not permitido(rol, identidad, metodo, ruta):
        return responder(403, {"mensaje": "La operacion no esta autorizada"})

    body = event.get("body") or ""
    try:
        body = base64.b64decode(body, validate=True) if event.get("isBase64Encoded") else body.encode()
        if len(body) > 262144:
            return responder(413, {"mensaje": "Cuerpo demasiado grande"})
        if rol == "ASEGURADO" and metodo == "POST":
            datos = json.loads(body)
            if not isinstance(datos, dict):
                return responder(400, {"mensaje": "Se esperaba un objeto JSON"})
            if datos.get("rutAsegurado") != identidad["rut"] or not identidad["rut"]:
                return responder(403, {"mensaje": "El RUT no corresponde al usuario autenticado"})
    except (ValueError, KeyError):
        return responder(400, {"mensaje": "El cuerpo de la solicitud es invalido"})

    query = event.get("rawQueryString", "")
    if "\r" in query or "\n" in query:
        return responder(400, {"mensaje": "La consulta es invalida"})
    headers = {"Content-Type": "application/json"}
    if ruta == "/api/v1/auth/validar":
        headers["Authorization"] = event.get("headers", {}).get("authorization", "")
    try:
        status, response, upstream_headers = backend(metodo, ruta + ("?" + query if query else ""),
                                                      body or None, headers)
        if rol == "ASEGURADO" and metodo == "GET" and status == 200:
            if json.loads(response).get("rutAsegurado") != identidad["rut"]:
                return responder(404, {"mensaje": "No existe la denuncia"})
        outgoing = {"content-type": "application/json; charset=utf-8"}
        if "Location" in upstream_headers:
            outgoing["location"] = urlsplit(upstream_headers["Location"]).path
        return {"statusCode": status, "headers": outgoing, "body": response.decode("utf-8")}
    except (OSError, ValueError, http.client.HTTPException):
        return responder(502, {"mensaje": "El microservicio no esta disponible"})


def procesar_mensaje(record):
    evento = json.loads(record["body"])
    identificador = evento["denunciaId"]
    folio = evento["folio"]
    if (evento.get("version"), evento.get("tipo")) != (1, "DenunciaRegistrada"):
        raise ValueError("Tipo o version de evento no admitidos")
    if type(identificador) is not int or identificador < 1 or not isinstance(folio, str) or not FOLIO.fullmatch(folio):
        raise ValueError("Folio o id invalido")
    query = urlencode({"folioEvento": folio})
    status, body, _ = backend("POST", f"/api/v1/procesador/denuncias/{identificador}?{query}")
    if status == 404:
        LOG.info("folio=%s mensaje=%s resultado=DENUNCIA_NO_ENCONTRADA", folio, record["messageId"])
        return
    if status != 200:
        raise RuntimeError(f"Procesador HTTP {status}")
    estado = json.loads(body)["estado"]
    LOG.info("folio=%s mensaje=%s estado=%s", folio, record["messageId"], estado)
    if estado == "PENDIENTE_TALLER":
        raise RuntimeError("Asignacion pendiente")


def worker(event, _context):
    errores = []
    for record in event["Records"]:
        try:
            procesar_mensaje(record)
        except (OSError, ValueError, KeyError, TypeError, RuntimeError, http.client.HTTPException) as error:
            LOG.warning("mensaje=%s reintento=%s", record["messageId"], type(error).__name__)
            errores.append({"itemIdentifier": record["messageId"]})
    return {"batchItemFailures": errores}
