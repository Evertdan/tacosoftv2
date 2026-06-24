package ai.ccsoft.elbuentaco.product;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.annotations.CreationTimestamp;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * Minimal catalog entity for Phase 0. The only JPA-mapped table so that
 * {@code hibernate.ddl-auto: validate} has something to check against the
 * Flyway-managed {@code products} schema (D-9). Money is {@link BigDecimal}
 * per D-11 — never float/double.
 *
 * <p>Column mapping is validated against {@code V1__init_schema_and_seed.sql}:
 * <ul>
 *   <li>{@code id BIGINT AUTO_INCREMENT PRIMARY KEY}</li>
 *   <li>{@code name VARCHAR(80) NOT NULL}</li>
 *   <li>{@code price DECIMAL(10,2) NOT NULL CHECK (price >= 0)}</li>
 *   <li>{@code category ENUM('GUISADO','ASADA','EXTRA','BEBIDA','POSTRE') NOT NULL}</li>
 *   <li>{@code active BOOLEAN NOT NULL DEFAULT TRUE}</li>
 *   <li>{@code sort_order INT NOT NULL DEFAULT 0}</li>
 *   <li>{@code created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP}</li>
 * </ul>
 * {@code CamelCaseToUnderscoresNamingStrategy} maps {@code sortOrder}->{@code sort_order}.
 */
@Entity
@Table(name = "products")
public class Product {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, length = 80)
    private String name;

    @Column(nullable = false, precision = 10, scale = 2)
    private BigDecimal price;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Category category;

    private boolean active;

    private int sortOrder;

    @CreationTimestamp
    private Instant createdAt;

    public enum Category {
        GUISADO,
        ASADA,
        EXTRA,
        BEBIDA,
        POSTRE
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getName() {
        return name;
    }

    public void setName(String name) {
        this.name = name;
    }

    public BigDecimal getPrice() {
        return price;
    }

    public void setPrice(BigDecimal price) {
        this.price = price;
    }

    public Category getCategory() {
        return category;
    }

    public void setCategory(Category category) {
        this.category = category;
    }

    public boolean isActive() {
        return active;
    }

    public void setActive(boolean active) {
        this.active = active;
    }

    public int getSortOrder() {
        return sortOrder;
    }

    public void setSortOrder(int sortOrder) {
        this.sortOrder = sortOrder;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public void setCreatedAt(Instant createdAt) {
        this.createdAt = createdAt;
    }
}
