package cl.duoc.siniestrofacil.denuncias.repository;

import cl.duoc.siniestrofacil.denuncias.model.Denuncia;
import cl.duoc.siniestrofacil.denuncias.model.EstadoDenuncia;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import jakarta.persistence.LockModeType;

import java.util.List;
import java.util.Optional;

@Repository
public interface DenunciaRepository extends JpaRepository<Denuncia, Long> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select d from Denuncia d where d.id = :id")
    Optional<Denuncia> buscarParaProcesar(@Param("id") Long id);

    Optional<Denuncia> findByFolio(String folio);

    List<Denuncia> findByRutAseguradoOrderByFechaRegistroDesc(String rutAsegurado);

    List<Denuncia> findByEstadoOrderByFechaRegistroAsc(EstadoDenuncia estado);

    boolean existsByFolio(String folio);
}
