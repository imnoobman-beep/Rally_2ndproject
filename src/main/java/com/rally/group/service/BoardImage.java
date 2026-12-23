package com.rally.group.service;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.Base64;
import java.util.Iterator;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.stream.MemoryCacheImageInputStream;
import static com.rally.group.service.GroupInput.invalid;

/** Small, private board attachments. Validate decoded dimensions before allocating pixels. */
final class BoardImage {
    static final int MAX_BYTES = 1024 * 1024;
    static final int MAX_SIDE = 2048;

    private BoardImage() {}

    static byte[] decode(String encoded) {
        if (encoded == null) return null; // explicit removal, or omitted by an older client
        if (encoded.length() > ((MAX_BYTES + 2) / 3) * 4) {
            throw invalid("이미지는 1MB 이하로 첨부해 주세요.");
        }
        byte[] raw;
        try {
            raw = Base64.getDecoder().decode(encoded);
        } catch (IllegalArgumentException ex) {
            throw invalid("올바른 이미지 파일이 아닙니다.");
        }
        if (raw.length > MAX_BYTES || raw.length == 0) throw invalid("이미지는 1MB 이하로 첨부해 주세요.");
        try (MemoryCacheImageInputStream input = new MemoryCacheImageInputStream(new ByteArrayInputStream(raw))) {
            Iterator<ImageReader> readers = ImageIO.getImageReaders(input);
            if (!readers.hasNext()) throw invalid("JPEG 또는 PNG 이미지만 첨부할 수 있습니다.");
            ImageReader reader = readers.next();
            try {
                String format = reader.getFormatName();
                if (!format.equalsIgnoreCase("JPEG") && !format.equalsIgnoreCase("PNG")) {
                    throw invalid("JPEG 또는 PNG 이미지만 첨부할 수 있습니다.");
                }
                reader.setInput(input, true, true);
                int width = reader.getWidth(0), height = reader.getHeight(0);
                if (width < 1 || height < 1 || width > MAX_SIDE || height > MAX_SIDE) {
                    throw invalid("이미지의 가로·세로는 각각 2048px 이하여야 합니다.");
                }
                BufferedImage image = reader.read(0);
                if (image == null) throw invalid("올바른 이미지 파일이 아닙니다.");
                // Re-encode without source EXIF/GPS metadata; no external image URLs.
                ByteArrayOutputStream output = new ByteArrayOutputStream();
                if (!ImageIO.write(image, format, output) || output.size() > MAX_BYTES) {
                    throw invalid("저장할 이미지가 1MB를 초과합니다. 더 작은 이미지를 선택해 주세요.");
                }
                return output.toByteArray();
            } finally {
                reader.dispose();
            }
        } catch (IOException ex) {
            throw invalid("이미지를 읽을 수 없습니다.");
        }
    }
}
