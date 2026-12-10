package implementations.java.compression.src.utils.fractal.codebook;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

import implementations.java.compression.src.utils.files.readers.BinarySequenceReader;
import implementations.java.compression.src.utils.files.readers.SequenceInput;
import implementations.java.compression.src.utils.files.writers.BinarySequenceWriter;
import implementations.java.compression.src.utils.files.writers.SequenceOutput;
import implementations.java.compression.src.utils.fractal.mapping.FractalMapping;
import implementations.java.compression.src.utils.fractal.transformation.TransformationType;

public class BinaryCodebook extends Codebook {

    public BinaryCodebook(int rangeSize, int domainSize, List<FractalMapping> mappings) {
        super(CodebookType.BINARY, rangeSize, domainSize, mappings);
    }

    /**
     * This constructor initializes the Codebook based on a path
     * on where to look for the codebook serialized file.
     * 
     * @param path Path to codebook file
     */

    public BinaryCodebook(String path) {
        super(path);
    }

    protected SequenceInput createSequenceInput(String path) throws IOException {
        return new BinarySequenceReader(path);
    }

    protected void deserialize(SequenceInput sr) throws IOException {

        // Read first two bytes. Should be magic number
        String magicNumber = sr.readString(2);

        if (!MAGIC_NUMBER.equals(magicNumber)) {
            throw new IllegalArgumentException(
                    "Magic number of image is not correct. Expected " + MAGIC_NUMBER + "but was: " + magicNumber);
        }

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

    protected SequenceOutput createSequenceOutput(String path) throws IOException {
        return new BinarySequenceWriter(path);
    }

    protected void serialize(SequenceOutput sw) throws IOException {

        serializeMetadata(sw);

        for (int i = 0; i < this.mappings.size(); i++) {
            FractalMapping fm = mappings.get(i);

            sw.write(fm.rangeX());

            sw.write(fm.rangeY());

            sw.write(fm.domainX());

            sw.write(fm.domainY());

            sw.write(fm.s(), 2);

            sw.write(fm.o(), 2);

            sw.write(fm.t().ordinal());
        }

    }

    protected void serializeMetadata(SequenceOutput sw) throws IOException {
        // Write the MAGIC_NUMBER
        sw.write(MAGIC_NUMBER);

        sw.write(rangeSize);

        sw.write(domainSize);

        // total rows
        sw.write(this.mappings.size());

    }

}
