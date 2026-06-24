package ai.ccsoft.elbuentaco;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * El Buen Taco POS entry point.
 *
 * <p>Phase 0: only the Spring context boots, Flyway applies V1, and
 * {@code /actuator/health} is exposed. Auth, capture, billing and sync
 * subsystems arrive in Fases 1-4.
 */
@SpringBootApplication
public class ElBuenTacoApplication {

    public static void main(String[] args) {
        SpringApplication.run(ElBuenTacoApplication.class, args);
    }
}
