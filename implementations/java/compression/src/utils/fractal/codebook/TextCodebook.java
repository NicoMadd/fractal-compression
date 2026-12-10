package implementations.java.compression.src.utils.fractal.codebook;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import implementations.java.compression.src.utils.files.readers.SequenceInput;
import implementations.java.compression.src.utils.files.readers.SequenceReader;
import implementations.java.compression.src.utils.files.writers.SequenceOutput;
import implementations.java.compression.src.utils.files.writers.SequenceWriter;
import implementations.java.compression.src.utils.fractal.mapping.FractalMapping;
import implementations.java.compression.src.utils.fractal.transformation.TransformationType;

public class TextCodebook extends Codebook {

    public TextCodebook(int rangeSize, int domainSize, List<FractalMapping> mappings) {
        super(CodebookType.TEXT, rangeSize, domainSize, mappings);
    }

    /**
     * This constructor initializes the Codebook based on a path
     * on where to look for the codebook serialized file.
     * 
     * @param path Path to codebook file
     */

    public TextCodebook(String path) {
        super(path);
    }

    protected SequenceOutput createSequenceOutput(String path) throws IOException {
        return new SequenceWriter(path);
    }

    protected SequenceInput createSequenceInput(String path) throws IOException {
        return new SequenceReader(path);
    }

    protected void deserialize(SequenceInput sr) throws IOException {

        // Read first two bytes. Should be magic number
        String magicNumber = sr.readString(2);

        if (!MAGIC_NUMBER.equals(magicNumber)) {
            throw new IllegalArgumentException(
                    "Magic number of image is not correct. Expected " + MAGIC_NUMBER + "but was: " + magicNumber);
        }

        sr.space();
        this.rangeSize = sr.readInt();
        this.domainSize = sr.readInt();
        int totalRows = sr.readInt();

        List<FractalMapping> mappings = new ArrayList<>();

        for (int i = 0; i < totalRows; i++) {
            FractalMapping fm = readMapping(sr);
            mappings.add(fm);
        }

        this.mappings = mappings;
    }

    /**
     * The fractal mapping is composed of 4 ints and 2 floats.
     * 
     * @param sr
     * @return
     * @throws IOException
     */
    protected FractalMapping readMapping(SequenceInput sr) throws IOException {
        int rangeX = sr.readInt();
        int rangeY = sr.readInt();
        int domainX = sr.readInt();
        int domainY = sr.readInt();
        float s = sr.readFloat();
        float o = sr.readFloat();

        TransformationType t = parseTransformation(sr);

        return new FractalMapping(rangeX, rangeY, domainX, domainY, s, o, t);
    }

    protected TransformationType parseTransformation(SequenceInput sr) throws IOException {
        int ordinal = sr.readInt();
        return TransformationType.values()[ordinal];
    }

    /**
     * Serializes the Codebook into a file.
     * 
     * @param path where to save the serialization
     * @throws Exception
     */
    public void save(String path) throws Exception {
        Path p = Path.of(path);
        Path parent = p.getParent();
        if (parent != null) {
            Files.createDirectories(parent);
        }

        try (SequenceOutput sw = new SequenceWriter(path)) {
            serialize(sw);
        } catch (IOException e) {
            throw new RuntimeException(e);
        }

    }

    protected void serialize(SequenceOutput sw) throws IOException {

        serializeMetadata(sw);

        for (int i = 0; i < this.mappings.size(); i++) {
            FractalMapping fm = mappings.get(i);

            sw.write(fm.rangeX());
            sw.space();
            sw.write(fm.rangeY());
            sw.space();
            sw.write(fm.domainX());
            sw.space();
            sw.write(fm.domainY());
            sw.space();
            sw.write(fm.s(), 2);
            sw.space();
            sw.write(fm.o(), 2);
            sw.space();
            sw.write(fm.t().ordinal());

            sw.bl();
        }

    }

    protected void serializeMetadata(SequenceOutput sw) throws IOException {
        // Write the MAGIC_NUMBER
        sw.write(MAGIC_NUMBER);

        // Write a space
        sw.space();

        sw.write(rangeSize);

        sw.space();

        sw.write(domainSize);

        sw.space();

        // total rows
        sw.write(this.mappings.size());

        // Breakline
        sw.bl();
    }

}
