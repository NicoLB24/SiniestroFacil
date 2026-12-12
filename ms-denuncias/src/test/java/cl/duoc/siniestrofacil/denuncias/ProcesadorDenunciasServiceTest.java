package cl.duoc.siniestrofacil.denuncias;

import cl.duoc.siniestrofacil.denuncias.client.PolizasClient;
import cl.duoc.siniestrofacil.denuncias.client.PolizasClient.VigenciaResponse;
import cl.duoc.siniestrofacil.denuncias.client.TalleresClient;
import cl.duoc.siniestrofacil.denuncias.client.TalleresClient.AsignacionResponse;
import cl.duoc.siniestrofacil.denuncias.client.TalleresClient.ResultadoAsignacion;
import cl.duoc.siniestrofacil.denuncias.dto.DenunciaResponseDTO;
import cl.duoc.siniestrofacil.denuncias.model.Denuncia;
import cl.duoc.siniestrofacil.denuncias.model.EstadoDenuncia;
import cl.duoc.siniestrofacil.denuncias.repository.DenunciaRepository;
import cl.duoc.siniestrofacil.denuncias.service.DenunciaMapper;
import cl.duoc.siniestrofacil.denuncias.service.ProcesadorDenunciasService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Reglas del procesador: la poliza debe existir, ser del mismo vehiculo y cubrir la fecha del siniestro. */
class ProcesadorDenunciasServiceTest {

    private static final LocalDate FECHA_SINIESTRO = LocalDate.of(2025, 10, 20);

    private final DenunciaRepository repositorio = mock(DenunciaRepository.class);
    private final PolizasClient polizas = mock(PolizasClient.class);
    private final TalleresClient talleres = mock(TalleresClient.class);
    private final ProcesadorDenunciasService procesador =
            new ProcesadorDenunciasService(repositorio, polizas, talleres, new DenunciaMapper());

    private Denuncia denuncia;

    @BeforeEach
    void denunciaRecibida() {
        denuncia = new Denuncia();
        denuncia.setFolio("SF-20251020-AAAA1111");
        denuncia.setRutAsegurado("12345678-9");
        denuncia.setNumeroPoliza("POL-1001");
        denuncia.setPatente("ABCD12");
        denuncia.setFechaSiniestro(FECHA_SINIESTRO.atTime(18, 30));
        denuncia.setComuna("Santiago");
        denuncia.setEstado(EstadoDenuncia.RECIBIDA);
        when(repositorio.buscarParaProcesar(1L)).thenReturn(Optional.of(denuncia));
    }

    private void polizaResponde(String patente, boolean vigente) {
        when(polizas.consultarVigencia("POL-1001", FECHA_SINIESTRO))
                .thenReturn(Optional.of(new VigenciaResponse("POL-1001", patente, vigente, "")));
    }

    @Test
    void polizaDelMismoVehiculoYVigenteAsignaTaller() {
        polizaResponde("AB-CD-12", true); // la comparacion ignora guiones y mayusculas
        when(talleres.solicitarAsignacion(any())).thenReturn(
                new ResultadoAsignacion(new AsignacionResponse(7L, 1L, "Taller Automotriz Central", "ASIGNADA"), null));

        DenunciaResponseDTO resultado = procesador.procesar(1L);

        assertThat(resultado.estado()).isEqualTo("TALLER_ASIGNADO");
        assertThat(resultado.tallerId()).isEqualTo(1L);
    }

    @Test
    void polizaDeOtroVehiculoRechazaLaDenuncia() {
        polizaResponde("WXYZ98", true);

        DenunciaResponseDTO resultado = procesador.procesar(1L);

        assertThat(resultado.estado()).isEqualTo("RECHAZADA");
        assertThat(resultado.detalleEstado()).contains("no cubre el vehiculo patente ABCD12");
        verify(talleres, never()).solicitarAsignacion(any());
    }

    @Test
    void polizaNoVigenteEnLaFechaDelSiniestroRechazaLaDenuncia() {
        polizaResponde("ABCD12", false);

        DenunciaResponseDTO resultado = procesador.procesar(1L);

        assertThat(resultado.estado()).isEqualTo("RECHAZADA");
        assertThat(resultado.detalleEstado()).contains("no estaba vigente en la fecha del siniestro (2025-10-20)");
        verify(talleres, never()).solicitarAsignacion(any());
    }

    @Test
    void polizaInexistenteRechazaLaDenuncia() {
        when(polizas.consultarVigencia("POL-1001", FECHA_SINIESTRO)).thenReturn(Optional.empty());

        assertThat(procesador.procesar(1L).estado()).isEqualTo("RECHAZADA");
    }

    @Test
    void sinCapacidadQuedaPendienteParaReintentar() {
        polizaResponde("ABCD12", true);
        when(talleres.solicitarAsignacion(any()))
                .thenReturn(new ResultadoAsignacion(null, "Sin talleres disponibles; se reintentara la asignacion"));

        assertThat(procesador.procesar(1L).estado()).isEqualTo("PENDIENTE_TALLER");
    }

    @Test
    void lasFechasSeComparanEnElDiaDelSiniestro() {
        denuncia.setFechaSiniestro(LocalDateTime.of(2025, 10, 20, 23, 59));
        polizaResponde("ABCD12", false);

        procesador.procesar(1L);

        verify(polizas).consultarVigencia("POL-1001", FECHA_SINIESTRO);
    }
}
