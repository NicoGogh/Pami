#pragma once

#include "steppers.hpp"
#include "speed_profile.hpp"


class pami{
    float omega;
    float velocity;
    float theta;
    float position;
    

    public:
    steppers *rStepper;
    steppers *lStepper;
    pami(steppers *rStepper, steppers *lStepper);
    float get_omega();
    float get_velocity();
    float get_theta();
    float get_position();
    void setDirection(bool forward);// true avancer, false reculer


};