import json
import unittest
from unittest.mock import patch

import handler


def evento(metodo, ruta, rol="", rut="12345678-9", body=None):
    return {
        "rawPath": ruta,
        "requestContext": {
            "http": {"method": metodo},
            "authorizer": {"lambda": {"rol": rol, "rut": rut}},
        },
        "body": json.dumps(body) if body is not None else None,
    }


class GatewayTest(unittest.TestCase):
    def test_ruta_del_consumidor_se_mantiene_privada(self):
        ruta = "/api/v1/procesador/denuncias/1"
        with patch("handler.backend") as backend:
            self.assertEqual(404, handler.proxy(evento("POST", ruta, "ADMIN"), None)["statusCode"])
            backend.assert_not_called()

    def test_asegurado_solo_puede_enviar_su_rut(self):
        ruta = "/api/v1/denuncias"
        with patch("handler.backend") as backend:
            response = handler.proxy(evento("POST", ruta, "ASEGURADO", body={"rutAsegurado": "otro"}), None)
            self.assertEqual(403, response["statusCode"])
            backend.assert_not_called()

    def test_no_entrega_folios_ajenos(self):
        ruta = "/api/v1/denuncias/folio/SF-20261128-12345678"
        with patch("handler.backend", return_value=(200, b'{"rutAsegurado":"otro"}', {})):
            self.assertEqual(404, handler.proxy(evento("GET", ruta, "ASEGURADO"), None)["statusCode"])

    def test_autorizador_consulta_servicio_identidad(self):
        body = b'{"valido":true,"rol":"ASEGURADO","rut":"12345678-9"}'
        with patch("handler.backend", return_value=(200, body, {})):
            resultado = handler.authorizer({"headers": {"authorization": "Bearer example"}}, None)
        self.assertTrue(resultado["isAuthorized"])
        self.assertEqual("ASEGURADO", resultado["context"]["rol"])


class WorkerTest(unittest.TestCase):
    def test_reintenta_solo_mensajes_pendientes_o_invalidos(self):
        def record(message_id, tipo="DenunciaRegistrada"):
            return {"messageId": message_id, "body": json.dumps({
                "version": 1, "tipo": tipo, "denunciaId": 1, "folio": "SF-20261128-12345678",
            })}

        event = {"Records": [record("ok"), record("pendiente"), record("invalido", "Otro")]}
        with patch("handler.backend", side_effect=[
            (200, b'{"estado":"TALLER_ASIGNADO"}', {}),
            (200, b'{"estado":"PENDIENTE_TALLER"}', {}),
        ]):
            response = handler.worker(event, None)
        self.assertEqual([{"itemIdentifier": "pendiente"}, {"itemIdentifier": "invalido"}],
                         response["batchItemFailures"])


if __name__ == "__main__":
    unittest.main()
