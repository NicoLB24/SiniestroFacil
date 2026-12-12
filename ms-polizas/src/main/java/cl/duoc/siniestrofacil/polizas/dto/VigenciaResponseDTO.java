package cl.duoc.siniestrofacil.polizas.dto;

import java.time.LocalDate;

public record VigenciaResponseDTO(
        String numeroPoliza,
        String patente,
        boolean vigente,
        LocalDate fechaConsulta,
        String mensaje) {
}
