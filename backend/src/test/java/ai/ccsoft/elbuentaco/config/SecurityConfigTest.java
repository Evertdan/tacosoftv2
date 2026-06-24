package ai.ccsoft.elbuentaco.config;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.ImportAutoConfiguration;
import org.springframework.boot.autoconfigure.flyway.FlywayAutoConfiguration;
import org.springframework.boot.autoconfigure.jdbc.DataSourceAutoConfiguration;
import org.springframework.boot.autoconfigure.jdbc.DataSourceTransactionManagerAutoConfiguration;
import org.springframework.boot.autoconfigure.orm.jpa.HibernateJpaAutoConfiguration;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Locks the C-2 fix: the security filter chain must compile, the Spring context must
 * load, and CORS must be wired from the {@code CorsConfigurationSource} bean (the chain
 * uses {@code Customizer.withDefaults()}, never a direct bean-method call).
 *
 * <p>Before the fix {@code SecurityConfig} did not compile (the chain called
 * {@code corsConfigurationSource()} bare while the bean declared a {@code @Value}
 * parameter), so the context could not load and these tests could not even run.
 *
 * <p>The DataSource / Hibernate / Flyway autoconfigurations are excluded so the web +
 * security context loads without a database: C-2 is purely a compile + security-wiring
 * defect, and the JPA entity↔schema {@code validate} gate is a separate acceptance item
 * that requires real MariaDB (verify-report W-3). H2 is kept on the test classpath only
 * so Spring Boot does not warn about a missing embedded DB candidate. Exclusions are
 * declared once via the type-safe {@link ImportAutoConfiguration} below (design §12.1 / §14.3).
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@ImportAutoConfiguration(exclude = {
        DataSourceAutoConfiguration.class,
        HibernateJpaAutoConfiguration.class,
        FlywayAutoConfiguration.class,
        DataSourceTransactionManagerAutoConfiguration.class
})
class SecurityConfigTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private CorsConfigurationSource corsConfigurationSource;

    @Test
    void corsConfigurationSourceBeanIsWiredWithConfiguredOrigins() {
        // The bean is auto-discovered by Spring Security's CORS support. Resolve its
        // registered config by path to read the origins sourced from app.cors.allowed-origins.
        assertThat(corsConfigurationSource).isInstanceOf(UrlBasedCorsConfigurationSource.class);
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/anything");
        request.setServletPath("/anything");
        CorsConfiguration config = corsConfigurationSource.getCorsConfiguration(request);
        assertThat(config).as("CORS config must be registered for /**").isNotNull();
        assertThat(config.getAllowedOrigins())
            .containsExactlyInAnyOrder("http://localhost:5173", "https://app.elbuentaco.mx");
    }

    @Test
    void corsPreflightReturnsAllowOriginForConfiguredOrigin() throws Exception {
        // @AutoConfigureMockMvc wires the SecurityFilterChain into MockMvc, so a CORS
        // preflight from an allowed origin must be accepted and echo the origin back in
        // Access-Control-Allow-Origin — proving the chain + CORS bean cooperate.
        mockMvc.perform(options("/actuator/health")
                .header("Origin", "https://app.elbuentaco.mx")
                .header("Access-Control-Request-Method", "GET"))
            .andExpect(status().isOk())
            .andExpect(header().string("Access-Control-Allow-Origin", "https://app.elbuentaco.mx"));
    }

    @Test
    void corsPreflightRejectsNonAllowedOrigin() throws Exception {
        // Locks the REJECTION path: a preflight from an origin NOT in the allow-list must
        // be rejected (403) and must NOT echo an Access-Control-Allow-Origin header. Without
        // this, setAllowedOrigins(List.of("*")) would pass the suite silently — the allow-list
        // would no longer be a real contract.
        mockMvc.perform(options("/anything")
                .header("Origin", "https://evil.example.com")
                .header("Access-Control-Request-Method", "GET"))
            .andExpect(status().isForbidden())
            .andExpect(header().doesNotExist("Access-Control-Allow-Origin"));
    }
}
