#include "controller.hpp"
#include "speed_profile.hpp"
#include "pami.hpp"
#include <stdio.h>


controller::controller(pami *pamis, speed_profile *speed_profile_dist, speed_profile *speed_profile_angle, float dt){
    this->pamis = pamis;
    this->speed_profile_dist = speed_profile_dist;
    this->speed_profile_angle = speed_profile_angle;
    this->dt = dt;
}
bool controller::isIdle(){
    if (this->speed_profile_dist->isDone() == true && this->speed_profile_angle->isDone()){
        return true;
    } 
    return false;
}

void controller::process(){

    if (this->speed_profile_dist->isDone() == false){
        this->speed_profile_dist->process();
        float targetSpeedDist = this->speed_profile_dist->getSpeed();

        if(speed_profile_dist->getDirection() < 0){
            this->pamis->rStepper->set_dir(1);
            this->pamis->lStepper->set_dir(1);
        }
        else{
            this->pamis->rStepper->set_dir(0);
            this->pamis->lStepper->set_dir(0);
        }
        this->pamis->rStepper->setSpeed(targetSpeedDist);
        this->pamis->lStepper->setSpeed(targetSpeedDist);
    }
    else if (this->speed_profile_angle->isDone() == false){
        this->speed_profile_angle->process();
        float wheelSpeed = this->speed_profile_angle->getSpeed() * (111.0f / 2.0f);

        if(speed_profile_angle->getDirection() < 0){
            this->pamis->rStepper->set_dir(1);
            this->pamis->lStepper->set_dir(0);
        }
        else{
            this->pamis->rStepper->set_dir(0);
            this->pamis->lStepper->set_dir(1);
        }
        this->pamis->rStepper->setSpeed(wheelSpeed);
        this->pamis->lStepper->setSpeed(wheelSpeed);
    }
    else{
        this->pamis->rStepper->setSpeed(0);
        this->pamis->lStepper->setSpeed(0);
    }
}