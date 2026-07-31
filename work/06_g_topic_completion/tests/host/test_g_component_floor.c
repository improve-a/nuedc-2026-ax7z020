#include "g_measurement.h"
#include <math.h>
#include <stdio.h>

int main(void)
{
    if (GComponentPeakIsSignal(4.999999999)) return 1;
    if (!GComponentPeakIsSignal(5.0)) return 2;
    if (!GComponentPeakIsSignal(5.000000001)) return 3;
    if (GComponentPeakIsSignal(-5.0)) return 4;
    if (GComponentPeakIsSignal(NAN)) return 5;
    if (GComponentPeakIsSignal(INFINITY)) return 6;
    puts("G_COMPONENT_FLOOR_UNIT_PASS threshold_mvpk=5.000");
    return 0;
}
