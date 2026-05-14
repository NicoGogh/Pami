#include "speed_profile.hpp"
#include "stdlib.h"
#include <cmath>
speed_profile::speed_profile(float aMax, float vMax, float dt){
    this->aMax = aMax;
    this->vMax = vMax;
    this->Ta = vMax/aMax;
    this->time = 0;
    this->direction=1;
    this->done = true;
    this->dt = dt;
    
}

void speed_profile::init_trajectory(float distance){
    this->done = false;
    this->time = 0;
    this->position = 0;
    this->speed = 0;
    if (distance < 0){
        this->direction = -1.0f;
    }
    else{
        this->direction = 1.0f;
    }
    this->target = this->direction * distance;
    this->Tc = this->target/this->vMax - this->Ta; // = (target - vMax*Ta) / vMax
    if (this->Tc < 0) { // dans ce cas : profil de vitesse triangulaire
        this->trapeze = false;
        this->Ta = std::sqrt(this->target/this->aMax);
        this->Tc = 0;
    }
    else{
        this->trapeze = true;
        this->Ta = vMax/aMax;
    }

}

float speed_profile::process(){
    this->time += this->dt;
    
    if (this->time < this->Ta){

        this->speed = this->aMax * this->time;
    }
    
    else if ( Ta < this->time && this->time < this->Ta + this->Tc ){

        this->speed = this->vMax;
    }
    else if ( this->Ta + this->Tc < this->time && this->time < this->Tc + 2*this->Ta) {

        this->speed = this->aMax * (this->Tc + 2*this->Ta - this->time);
    }
    else{
        this->done = true;
        return this->target;
    }

    this->position += this->direction * this->speed * dt;
    // in case of position overshot. 
    if (std::abs(this->position) >= std::abs(target)){
        this->done = true;
        return this->target;
    }
    return this->position ;
}

float speed_profile::getSpeed(){
    return this->speed;
}

bool speed_profile::isDone(){
    return this->done;
}

int speed_profile::getDirection(){
    return this->direction;
}