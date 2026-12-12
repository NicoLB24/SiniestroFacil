package cl.duoc.siniestrofacil.talleres.model;

import java.util.List;

public enum EstadoAsignacion {
    ASIGNADA,
    RECIBIDO,
    FINALIZADA,
    CANCELADA;

    /** Estados que ocupan capacidad del taller. */
    public static final List<EstadoAsignacion> ACTIVOS = List.of(ASIGNADA, RECIBIDO);
}
