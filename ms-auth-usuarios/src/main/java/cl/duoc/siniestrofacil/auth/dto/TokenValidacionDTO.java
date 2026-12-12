package cl.duoc.siniestrofacil.auth.dto;

import java.time.Instant;

public record TokenValidacionDTO(
        boolean valido,
        Long usuarioId,
        String email,
        String rol,
        String rut,
        Long tallerId,
        Instant expira) {
}
