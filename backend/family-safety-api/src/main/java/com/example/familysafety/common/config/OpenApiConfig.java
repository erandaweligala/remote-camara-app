package com.example.familysafety.common.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.security.SecurityScheme;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class OpenApiConfig {

    @Bean
    public OpenAPI familySafetyOpenApi() {
        return new OpenAPI()
                .info(new Info().title("Family Safety API").version("v1")
                        .description("Consent-based parental-control backend. Parent endpoints use a JWT access "
                                + "token; child-device endpoints use a device credential (prefix fsd_)."))
                .components(new Components()
                        .addSecuritySchemes("parentJwt", new SecurityScheme()
                                .type(SecurityScheme.Type.HTTP).scheme("bearer").bearerFormat("JWT"))
                        .addSecuritySchemes("deviceCredential", new SecurityScheme()
                                .type(SecurityScheme.Type.HTTP).scheme("bearer")));
    }
}
