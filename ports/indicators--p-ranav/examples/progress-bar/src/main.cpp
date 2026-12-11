#include <indicators/progress_bar.hpp>
#include <iostream>

int main() {
    indicators::ProgressBar bar{
        indicators::option::BarWidth{20},
        indicators::option::ShowPercentage{true},
        indicators::option::PrefixText{"Building "},
    };
    bar.set_progress(100);
    std::cout << "\nindicators ProgressBar OK\n";
    return 0;
}
