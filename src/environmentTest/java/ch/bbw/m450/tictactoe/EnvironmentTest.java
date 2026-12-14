package ch.bbw.m450.tictactoe;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;

/**
 * Umgebungsprüfungen (TC-13): prüft von aussen, ob eine deployte Umgebung die Umgebungsmatrix erfüllt.
 * Nur lesend: GET-Anfragen und ein einzelner Verbindungsversuch, nichts wird verändert.
 * Ob die Umgebung läuft und die richtige Version hat, prüft der Smoke-Test, nicht diese Klasse.
 *
 * Zielumgebung aus Umgebungsvariablen (in der Pipeline aus dem GitHub Environment):
 * TARGET_ENVIRONMENT (staging|prod), FRONTEND_URL, CONSOLE_URL.
 */
@Timeout(30) // eine nicht erreichbare Umgebung lässt den Test scheitern, statt den Build hängen zu lassen
class EnvironmentTest {

    private static final Duration TIMEOUT = Duration.ofSeconds(5);
    private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();

    private final String environment = required("TARGET_ENVIRONMENT");
    private final URI frontend = URI.create(withSlash(required("FRONTEND_URL")));
    private final URI console = URI.create(withSlash(required("CONSOLE_URL")));

    @Test
    @DisplayName("TZ-U01: Frontend verwendet Web-Konsole und Versionsabfrage derselben Umgebung")
    void frontendUsesBackendOfSameEnvironment() throws Exception {
        var config = get(frontend.resolve("config.js")).body();

        assertThat(URI.create(configValue(config, "consoleUrl")).getHost()).isEqualTo(console.getHost());
        assertThat(URI.create(configValue(config, "versionUrl")).getHost()).isEqualTo(console.getHost());
    }

    @Test
    @DisplayName("TZ-U02: config.js nennt die richtige Umgebung")
    void configNamesEnvironment() throws Exception {
        assertThat(configValue(get(frontend.resolve("config.js")).body(), "environment")).isEqualTo(environment);
    }

    @Test
    @DisplayName("TZ-U03: staging zeigt den Hinweis STAGING")
    void stagingShowsNotice() throws Exception {
        assumeTrue(environment.equals("staging"), "nur staging");
        // app.js blendet den Umgebungsnamen ein, ausser auf prod (Wert aus config.js, TZ-U02)
        assertThat(get(frontend.resolve("app.js")).body()).contains("env-notice").contains("!== \"prod\"");
    }

    @Test
    @DisplayName("TZ-U04: prod zeigt keinen staging-Hinweis")
    void prodShowsNoStagingNotice() throws Exception {
        assumeTrue(environment.equals("prod"), "nur prod");
        assertThat(get(frontend).body()).doesNotContainIgnoringCase("staging");
        assertThat(get(frontend.resolve("config.js")).body()).doesNotContainIgnoringCase("staging");
    }

    @Test
    @DisplayName("TZ-U05: Auf prod ist Port 22 von aussen nicht erreichbar")
    void prodHasNoSsh() {
        assumeTrue(environment.equals("prod"), "nur prod");
        assertThrows(IOException.class, () -> {
            try (var socket = new Socket()) {
                socket.connect(new InetSocketAddress(console.getHost(), 22), (int) TIMEOUT.toMillis());
            }
        }, "Port 22 ist offen");
    }

    @Test
    @DisplayName("TZ-U06: prod verrät keine internen Informationen (Server-Version, Stacktraces)")
    void prodShowsNoInternals() throws Exception {
        assumeTrue(environment.equals("prod"), "nur prod");
        var notFound = get(console.resolve("does-not-exist"));

        assertThat(notFound.headers().firstValue("Server").orElse("")).doesNotContainPattern("\\d");
        assertThat(notFound.body()).doesNotContainPattern("\\d+\\.\\d+\\.\\d+").doesNotContain("Exception");
        // /version liefert nur die Versionsnummer, nichts weiter
        assertThat(get(console.resolve("version")).body().strip()).matches("\\d+\\.\\d+\\.\\d+");
    }

    private static HttpResponse<String> get(URI uri) throws Exception {
        var request = HttpRequest.newBuilder(uri).timeout(TIMEOUT).GET().build();
        return HTTP.send(request, HttpResponse.BodyHandlers.ofString());
    }

    // liest z. B. consoleUrl: "http://1.2.3.4/" aus config.js
    private static String configValue(String config, String key) {
        Matcher m = Pattern.compile(key + "\\s*:\\s*\"([^\"]*)\"").matcher(config);
        assertThat(m.find()).as("config.js enthält %s", key).isTrue();
        return m.group(1);
    }

    private static String required(String name) {
        var value = System.getenv(name);
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("Umgebungsvariable " + name + " fehlt");
        }
        return value;
    }

    private static String withSlash(String url) {
        return url.endsWith("/") ? url : url + "/";
    }
}
