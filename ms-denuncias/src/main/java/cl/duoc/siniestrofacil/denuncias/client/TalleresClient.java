package cl.duoc.siniestrofacil.denuncias.client;

import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

@Component
public class TalleresClient {

    public record AsignacionRequest(Long denunciaId, String folio, String patente, String comuna) {
    }

    public record AsignacionResponse(Long id, Long tallerId, String tallerNombre, String estado) {
    }

    public record ResultadoAsignacion(AsignacionResponse asignacion, String motivoFallo) {
        public boolean exitosa() {
            return asignacion != null;
        }
    }

    private final RestClient restClient;

    public TalleresClient(@Qualifier("talleresRestClient") RestClient restClient) {
        this.restClient = restClient;
    }

    // Si no hay talleres (409) o el servicio esta caido no se lanza error: queda pendiente.
    public ResultadoAsignacion solicitarAsignacion(AsignacionRequest request) {
        try {
            AsignacionResponse respuesta = restClient.post()
                    .uri("/api/v1/asignaciones")
                    .header("X-Idempotencia", "true")
                    .body(request)
                    .retrieve()
                    .body(AsignacionResponse.class);
            return new ResultadoAsignacion(respuesta, null);
        } catch (HttpClientErrorException.Conflict e) {
            return new ResultadoAsignacion(null, "Sin talleres disponibles; se reintentara la asignacion");
        } catch (RestClientException e) {
            return new ResultadoAsignacion(null, "ms-talleres no disponible; se reintentara la asignacion");
        }
    }
}
