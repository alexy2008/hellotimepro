package pro.hellotime.rotation;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.core.util.DefaultIndenter;
import com.fasterxml.jackson.core.util.DefaultPrettyPrinter;

import java.io.IOException;
import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.regex.Pattern;

final class ExportData {
    private static final Pattern LINK = Pattern.compile("/capsules/([A-Z0-9]{8})(?=$|[/#?\\s])", Pattern.CASE_INSENSITIVE);
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss", Locale.SIMPLIFIED_CHINESE)
            .withZone(Capsule.LOCAL);

    private ExportData() {}

    static String clipboardCode(String source) {
        if (source == null) return "";
        source = source.strip();
        if (source.matches("[A-Za-z0-9]{8}")) return source.toUpperCase(Locale.ROOT);
        var found = LINK.matcher(source);
        return found.find() ? found.group(1).toUpperCase(Locale.ROOT) : "";
    }

    static String json(JsonNode capsule, Instant at) throws IOException {
        var data = Api.JSON.createObjectNode();
        data.put("exportedAt", at.toString());
        data.put("exportedBy", "JavaFX");
        data.set("capsule", capsule);
        var printer = new DefaultPrettyPrinter()
                .withObjectIndenter(new DefaultIndenter("  ", "\n"))
                .withArrayIndenter(new DefaultIndenter("  ", "\n"));
        printer = printer.withSeparators(com.fasterxml.jackson.core.util.Separators.createDefaultInstance()
                .withObjectFieldValueSpacing(com.fasterxml.jackson.core.util.Separators.Spacing.AFTER));
        return Api.JSON.writer(printer).writeValueAsString(data) + "\n";
    }

    static String markdown(Capsule capsule, Instant at) {
        String created = TIME.format(capsule.createdAt()) + "（" + capsule.createdAt() + "）";
        String opens = TIME.format(capsule.openAt()) + "（" + capsule.openAt() + "）";
        return "# " + capsule.title() + "\n\n"
                + "- 胶囊码：`" + capsule.code() + "`\n"
                + "- 创建者：" + capsule.author() + "\n"
                + "- 创建时间：" + created + "\n"
                + "- 开启时间：" + opens + "\n"
                + "- 状态：" + (capsule.opened() ? "已开启" : "未开启") + "\n"
                + "- 公开到广场：" + (capsule.inPlaza() ? "是" : "否") + "\n"
                + "- 收藏数：" + capsule.favorites() + "\n\n"
                + "---\n\n" + (capsule.content() == null ? "（未到开启时间，正文尚未解封。）" : capsule.content()) + "\n\n"
                + "> 由 HelloTime Pro · JavaFX 导出于 " + TIME.format(at) + "（" + at + "）\n";
    }
}
