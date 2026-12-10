package implementations.java.compression.src.utils.fractal.codebook;

import java.util.List;

import implementations.java.compression.src.utils.fractal.mapping.FractalMapping;

public enum CodebookType {
    TEXT(".fc"),
    BINARY(".bfc");

    private final String fileExtension;

    CodebookType(String fileExtension) {
        this.fileExtension = fileExtension;
    }

    public String getFileExtension() {
        return fileExtension;
    }

    public Codebook build(String string) {
        return switch (this) {
            case TEXT -> new TextCodebook(string);
            case BINARY -> new BinaryCodebook(string);
            default -> throw new IllegalArgumentException("Unsupported codebook type: " + this);
        };
    }

    public Codebook build(int rangeSize, int domainSize, List<FractalMapping> mappings) {
        return switch (this) {
            case TEXT -> new TextCodebook(rangeSize, domainSize, mappings);
            case BINARY -> new BinaryCodebook(rangeSize, domainSize, mappings);
            default -> throw new IllegalArgumentException("Unsupported codebook type: " + this);
        };
    }

}
