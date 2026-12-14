CXX := g++
CXXFLAGS := -O2 -std=c++17 -Wall -Wextra -Wno-unused-parameter -Isrc
LDFLAGS := -lX11 -lGL -ldl -pthread

SRCS := $(wildcard src/*.cpp)
OBJS := $(SRCS:.cpp=.o)
TARGET := dungeonfps

.PHONY: all clean test smoke

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $^ $(LDFLAGS)

src/%.o: src/%.cpp
	$(CXX) $(CXXFLAGS) -c -o $@ $<

test: $(TARGET)
	./$(TARGET) --test

smoke: $(TARGET)
	./$(TARGET) --smoke

clean:
	rm -f $(OBJS) $(TARGET) dungeonfps_single
