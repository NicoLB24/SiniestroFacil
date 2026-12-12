package cl.duoc.siniestrofacil.denuncias.service;

import cl.duoc.siniestrofacil.denuncias.model.Denuncia;

public interface PublicadorEventos {

    void publicarDenunciaRegistrada(Denuncia denuncia);
}
