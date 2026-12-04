package cl.duoc.siniestrofacil.talleres.repository;

import cl.duoc.siniestrofacil.talleres.model.Taller;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;
import jakarta.persistence.LockModeType;

import java.util.List;

@Repository
public interface TallerRepository extends JpaRepository<Taller, Long> {

    List<Taller> findByActivoTrue();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select t from Taller t where t.activo = true order by t.id")
    List<Taller> buscarActivosParaAsignacion();

    List<Taller> findByComunaIgnoreCase(String comuna);
}
