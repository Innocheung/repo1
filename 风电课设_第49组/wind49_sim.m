%% 风电机组监测与控制课程设计 —— 第49组  低/高风速两阶段仿真（脚本版）
% 与 Simulink 模型逐块对应，用于核对 Simulink 仿真结果。
% 直接运行即可得到说明书中的全部仿真曲线。
clear; clc; close all;

%% ---------------- 机组参数（任务书） ----------------
R      = 12;            % 叶片长度 m
P_N    = 180e3;         % 额定功率 W
n_gN   = 1000;          % 高速轴额定转速 r/min
lamopt = 7;             % 最佳叶尖速比
N      = 25;            % 增速比
Jr     = 55500;         % 风轮转动惯量 kg.m^2
Jg     = 1800;          % 发电机转动惯量（按已折算到低速轴处理）
J      = Jr + Jg;       % 57300 kg.m^2
rho    = 1.225;
w_rN   = n_gN/N*2*pi/60;        % 4.1888 rad/s
Te_N   = P_N/(n_gN*2*pi/60);    % 1718.9 N.m
dt     = 1e-3;

% Cp 经验公式
cpf = @(lam,b) 0.22*(116./(1./(1./(lam+0.08*b)-0.035./(b.^3+1))) - 0.4*b - 5) ...
               .*exp(-12.5*(1./(lam+0.08*b)-0.035./(b.^3+1)));

%% ================= 一、低于额定风速：转速 PI 控制 =================
% 第49组低风速：基本风5，阵风(1,8,10)，渐变风(2,22,10)
Vb=5; G=1; T1G=8; TG=10; Rm=2; T1R=22; TR=10; tend=50;
t  = 0:dt:tend;
vG = (t>=T1G & t<=T1G+TG).*G/2.*(1-cos(2*pi*(t-T1G)/TG));
vR = (t>=T1R & t<=T1R+TR).*Rm.*(t-T1R)/TR;
V  = Vb + vG + vR;

gains = [8000 10000; 1000 500];          % A组 / B组 (Kp Ki)
for g = 1:2
    Kp = gains(g,1); Ki = gains(g,2);
    w  = lamopt*Vb/R;                                    % 初始风轮转速 2.9167 rad/s
    I  = 0.5*rho*pi*R^2*Vb^3*cpf(lamopt,0)/w/N;          % 积分器初值 = 初始发电机转矩
    W = zeros(size(t)); Wref = W; Te = W; CP = W; LAM = W;
    for k = 1:numel(t)
        lam  = w*R/V(k);
        cp   = cpf(lam,0);
        Tr   = 0.5*rho*pi*R^2*V(k)^3*cp/w;
        wref = lamopt*V(k)/R;
        e    = w - wref;
        u    = Kp*e + I;
        te   = min(max(u,0),Te_N);                       % 限幅 0~Te_N
        if ~((u>Te_N && e>0) || (u<0 && e<0))            % 积分钳位
            I = I + Ki*e*dt;
        end
        W(k)=w; Wref(k)=wref; Te(k)=te; CP(k)=cp; LAM(k)=lam;
        w = w + (Tr - N*te)/J*dt;                        % 传动系统
    end
    figure('Name',sprintf('低风速 Kp=%g Ki=%g',Kp,Ki));
    subplot(2,1,1); plot(t,Wref,'r--',t,W,'b','LineWidth',1.2); grid on;
    legend('参考转速','实际转速'); xlabel('时间 t/s'); ylabel('\omega_r /(rad/s)');
    title(sprintf('风轮转速  K_p=%g, K_i=%g',Kp,Ki));
    subplot(2,1,2); plot(t,Te,'b','LineWidth',1.2); grid on;
    xlabel('时间 t/s'); ylabel('T_e /(N\cdotm)'); title('发电机转矩');
    fprintf('低风速 Kp=%g Ki=%g: 转速误差RMS=%.4f rad/s, Te范围 %.1f~%.1f N.m\n', ...
        Kp,Ki,sqrt(mean((W-Wref).^2)),min(Te),max(Te));
    if g==1
        figure('Name','低风速 Cp 与 lambda');
        yyaxis left;  plot(t,CP,'LineWidth',1.2); ylabel('C_p');
        yyaxis right; plot(t,LAM,'--','LineWidth',1.2); ylabel('\lambda');
        grid on; xlabel('时间 t/s');
    end
end
figure('Name','低风速组合风速'); plot(t,V,'LineWidth',1.4); grid on;
xlabel('时间 t/s'); ylabel('v /(m/s)'); title('低风速阶段组合风速');

%% ================= 二、高于额定风速：恒转速 + 桨距角 PI 控制 =================
% 第49组高风速：基本风12，阵风(3,86,12)，渐变风(1,62,14)
Vb=12; G=3; T1G=86; TG=12; Rm=1; T1R=62; TR=14; tend=120;
t  = 0:dt:tend;
vG = (t>=T1G & t<=T1G+TG).*G/2.*(1-cos(2*pi*(t-T1G)/TG));
vR = (t>=T1R & t<=T1R+TR).*Rm.*(t-T1R)/TR;
V  = Vb + vG + vR;

Tref = 20;          % 转矩参考 kN.m
tau  = 0.5;         % 执行机构时间常数 s
rate = 10;          % 变桨速率限制 deg/s
bmin = 0; bmax = 45;
gains = [0.5 2.0; 0.1 0.3];
for g = 1:2
    Kp = gains(g,1); Ki = gains(g,2);
    w = w_rN; I = 0; x = 0; b = 0;
    B = zeros(size(t)); TR_ = B; CP = B;
    for k = 1:numel(t)
        lam = w*R/V(k);
        cp  = cpf(lam,b);
        Tr  = 0.5*rho*pi*R^2*V(k)^3*cp/w;
        e   = Tr/1e3 - Tref;
        u   = Kp*e + I;
        bref = min(max(u,bmin),bmax);
        if ~((u>bmax && e>0) || (u<bmin && e<0))
            I = I + Ki*e*dt;
        end
        x  = x + (bref - x)/tau*dt;                      % 惯性环节 1/(tau*s+1)
        db = min(max(x - b, -rate*dt), rate*dt);         % Rate Limiter
        B(k)=b; TR_(k)=Tr; CP(k)=cp;
        b  = b + db;
    end
    figure('Name',sprintf('高风速 Kp=%g Ki=%g',Kp,Ki));
    subplot(4,1,1); plot(t,V,'LineWidth',1.2); grid on; ylabel('v /(m/s)'); title(sprintf('K_p=%g, K_i=%g',Kp,Ki));
    subplot(4,1,2); plot(t,B,'LineWidth',1.2); grid on; ylabel('\beta /(\circ)');
    subplot(4,1,3); plot(t,CP,'LineWidth',1.2); grid on; ylabel('C_p');
    subplot(4,1,4); plot(t,TR_/1e3,'b',t,Tref*ones(size(t)),'r--','LineWidth',1.2); grid on;
    ylabel('T_r /(kN\cdotm)'); xlabel('时间 t/s');
    m = t>20;
    fprintf('高风速 Kp=%g Ki=%g: beta %.2f~%.2f deg, Cp %.3f~%.3f, Tr %.2f~%.2f kN.m\n', ...
        Kp,Ki,min(B(m)),max(B(m)),min(CP(m)),max(CP(m)),min(TR_(m))/1e3,max(TR_(m))/1e3);
end
