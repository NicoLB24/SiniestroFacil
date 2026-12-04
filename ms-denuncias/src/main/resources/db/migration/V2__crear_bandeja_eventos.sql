CREATE TABLE denuncia_eventos (
    denuncia_id BIGINT PRIMARY KEY,
    folio VARCHAR(40) NOT NULL,
    disponible_en TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_evento_denuncia FOREIGN KEY (denuncia_id) REFERENCES denuncias(id) ON DELETE CASCADE
);
CREATE INDEX ix_denuncia_eventos_disponibles ON denuncia_eventos (disponible_en, denuncia_id);
