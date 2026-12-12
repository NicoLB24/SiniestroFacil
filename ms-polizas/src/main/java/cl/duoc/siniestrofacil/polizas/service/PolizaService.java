package cl.duoc.siniestrofacil.polizas.service;

import cl.duoc.siniestrofacil.polizas.dto.PolizaRequestDTO;
import cl.duoc.siniestrofacil.polizas.dto.PolizaResponseDTO;
import cl.duoc.siniestrofacil.polizas.dto.VigenciaResponseDTO;

import java.time.LocalDate;
import java.util.List;

public interface PolizaService {

    List<PolizaResponseDTO> listar(String rutAsegurado);

    PolizaResponseDTO obtenerPorId(Long id);

    PolizaResponseDTO obtenerPorNumero(String numeroPoliza);

    PolizaResponseDTO crear(PolizaRequestDTO request);

    PolizaResponseDTO actualizar(Long id, PolizaRequestDTO request);

    void eliminar(Long id);

    /** Indica si la poliza cubre la fecha indicada (si es null se usa la fecha de hoy). */
    VigenciaResponseDTO validarVigencia(String numeroPoliza, LocalDate fecha);
}
