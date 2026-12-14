package ch.bbw.m450.tictactoe;

import static org.assertj.core.api.Assertions.assertThat;

import ch.bbw.m450.tictactoe.TicTacToePlayer.Stone;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * The rules on the web page must describe the game as it really is (Abnahme v1.8.0, Fehler 1:
 * the page said fields 1-9, the game uses 0-8). Compares the page with the board the game prints.
 */
class RulesTextTest {

	private static final Path INDEX = Path.of("frontend", "index.html");

	@Test
	@DisplayName("TZ-11: Feldnummern in den Regeln = Feldnummern im Spiel")
	void rulesGridMatchesEmptyBoardOfTheGame() throws IOException {
		var html = Files.readString(INDEX);
		var pre = Pattern.compile("<pre>(.*?)</pre>", Pattern.DOTALL).matcher(html);
		assertThat(pre.find()).as("rules grid <pre> in %s", INDEX).isTrue();

		var board = TicTacToeMain.toString(new Stone[TicTacToeMain.BOARD_SIZE]);
		assertThat(normalize(pre.group(1))).isEqualTo(normalize(board));
	}

	@Test
	@DisplayName("TZ-11: Regeltext nennt den Bereich, den das Spiel annimmt")
	void rulesTextNamesTheRangeOfTheGame() throws IOException {
		assertThat(Files.readString(INDEX)).contains("von 0 bis " + (TicTacToeMain.BOARD_SIZE - 1));
	}

	// without ANSI colours and trailing blanks, so only the numbers and their layout count
	private static String normalize(String s) {
		return s.replaceAll("\033\\[[0-9;]*m", "").lines().map(String::strip).collect(Collectors.joining("\n"));
	}
}
