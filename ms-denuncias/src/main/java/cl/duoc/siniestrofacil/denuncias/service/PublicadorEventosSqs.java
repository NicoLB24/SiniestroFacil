package cl.duoc.siniestrofacil.denuncias.service;

import cl.duoc.siniestrofacil.denuncias.model.Denuncia;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import software.amazon.awssdk.services.sqs.SqsClient;

@Component
@ConditionalOnProperty(name = "eventos.sqs.habilitado", havingValue = "true")
public class PublicadorEventosSqs implements PublicadorEventos {
    private static final Logger log = LoggerFactory.getLogger(PublicadorEventosSqs.class);
    private final JdbcTemplate jdbc;
    private final SqsClient sqs;
    private final ObjectMapper json;
    private final String cola;

    public PublicadorEventosSqs(JdbcTemplate jdbc, SqsClient sqs, ObjectMapper json,
                                @Value("${eventos.sqs.url}") String cola) {
        this.jdbc = jdbc;
        this.sqs = sqs;
        this.json = json;
        this.cola = cola;
    }

    @Override
    public void publicarDenunciaRegistrada(Denuncia denuncia) {
        jdbc.update("INSERT INTO denuncia_eventos (denuncia_id, folio) VALUES (?, ?)",
                denuncia.getId(), denuncia.getFolio());
    }

    @Scheduled(fixedDelayString = "${eventos.sqs.intervalo-ms:1500}")
    @Transactional
    public void enviarPendientes() {
        var eventos = jdbc.query("""
                SELECT denuncia_id, folio FROM denuncia_eventos
                WHERE disponible_en <= CURRENT_TIMESTAMP
                ORDER BY disponible_en, denuncia_id
                LIMIT 10 FOR UPDATE SKIP LOCKED
                """, (fila, i) -> new Evento(1, "DenunciaRegistrada", fila.getLong(1), fila.getString(2)));

        for (Evento evento : eventos) {
            try {
                String cuerpo = json.writeValueAsString(evento);
                var enviado = sqs.sendMessage(pedido -> pedido.queueUrl(cola).messageBody(cuerpo));
                log.info("Evento {} publicado en SQS, mensaje={}", evento.folio(), enviado.messageId());
            } catch (Exception e) {
                log.warn("SQS: se reintentara el evento {} ({})", evento.folio(), e.getClass().getSimpleName());
                jdbc.update("UPDATE denuncia_eventos SET disponible_en = ? WHERE denuncia_id = ?",
                        Timestamp.from(Instant.now().plusSeconds(30)), evento.denunciaId());
                continue;
            }
            jdbc.update("DELETE FROM denuncia_eventos WHERE denuncia_id = ?", evento.denunciaId());
        }
    }

    private record Evento(int version, String tipo, long denunciaId, String folio) {
    }
}
