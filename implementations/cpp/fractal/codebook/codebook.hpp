#pragma once

#include <fstream>
#include <string>
#include <vector>
#include "../mapping/fractal-mapping.hpp"
#include "../../files/writers/sequence-output.hpp"
#include "../../files/readers/sequence-reader.hpp"

using namespace std;

class Codebook {

    static constexpr int kTransformationTypeCount = 8;

    public:
        Codebook();
        Codebook(int rangeSize, int domainSize, vector<FractalMapping>* mappings);

        int getRangeSize() const { return rangeSize; }
        int getDomainSize() const { return domainSize; }
        const vector<FractalMapping>& getMappings() const { return mappings; }

        void save(string path);
        void read(string path);

    private:
        int rangeSize;
        int domainSize;
        vector<FractalMapping> mappings;

        virtual void serialize(SequenceOutput& out) = 0;
        virtual void deserialize(SequenceReader& in) = 0;
};


class TextCodebook : public Codebook {
    public:
        TextCodebook();
        TextCodebook(int rangeSize, int domainSize, vector<FractalMapping>* mappings);
};

class BinaryCodebook : public Codebook {
    public:
        BinaryCodebook();
        BinaryCodebook(int rangeSize, int domainSize, vector<FractalMapping>* mappings);
};
