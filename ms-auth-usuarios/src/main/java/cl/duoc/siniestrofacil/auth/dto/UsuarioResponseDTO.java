package cl.duoc.siniestrofacil.auth.dto;

import java.time.LocalDateTime;

public record UsuarioResponseDTO(
        Long id,
        String nombre,
        String email,
        String rut,
        String rol,
        Long tallerId,
        boolean activo,
        LocalDateTime fechaCreacion) {
}
