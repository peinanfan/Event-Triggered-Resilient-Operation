clear; clc;
yalmip('clear');
%% ================== 基本参数 ==================
T = 288;
dt_h = 0.25;          % 15 min
Np_set = 16;          % 预测窗口：4 h 
%% ================== 风光/负荷参数 ==================
totalLoad_kW = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'E98:E385')';

WT_pre_kW1 = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'Sheet1', 'Range', 'D25820:D26107')';

PV_pre_kW1 = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'sheet1', 'Range', 'E25820:E26107')';

WT_pre_kW = [WT_pre_kW1/2; WT_pre_kW1/2];
PV_pre_kW = [PV_pre_kW1/2; PV_pre_kW1/2];

Tout_C = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'K98:K385')';
%% ================== 柴发参数 ==================
DG_Pmax_kW = 60;
DG_Pmin_kW = 0;
%% ================== 电储参数 ==================
BESS_Pch_max_kW = 80;
BESS_Pdis_max_kW = 80;
BESS_Emax_kWh = 150;
BESS_Emin_kWh = 20;

BESS_E0_kWh = [74.8148721920763, 135.692279189711]';

eta_ch = 0.90;
eta_dis = 0.90;
%% ================== 氢系统参数 ==================
Pel_max_kW = 30;
Pfc_max_kW = 30;
Hmax_kWh = 1200;
Hmin_kWh = 50;

H0_kWh = [50, 50]';

eta_el = 0.70;
eta_fc = 0.65;
%% ================== 热模型参数 ==================
Tin0_C = 22;
Tmin_C = 20;
Tmax_C = 26;

EB_Pmax_kW = 120;
eta_EB = 0.95;
eta_DG = 0.45;

a_T = 0.96;
b_T = 0.02;
%% ================== MPC结果存储 ==================
P_dg_act = zeros(2, T);
P_wt_act = zeros(2, T);
P_pv_act = zeros(2, T);

P_ch_act = zeros(2, T);
P_dis_act = zeros(2, T);
E_bess_act = zeros(2, T+1);

Pel_act = zeros(2, T);
Pfc_act = zeros(2, T);
H_act = zeros(2, T+1);

P_EB_act = zeros(1, T);
Tin_act = zeros(1, T+1);

Obj_act = zeros(1, T);
solve_flag = zeros(1, T);
%% ================== 初始状态 ==================
E_bess_now = BESS_E0_kWh;
H_now = H0_kWh;
Tin_now = Tin0_C;

E_bess_act(:,1) = E_bess_now;
H_act(:,1) = H_now;
Tin_act(1) = Tin_now;
%% ================== 求解器设置 ==================
opt = sdpsettings('solver', 'gurobi', 'verbose', 0, 'gurobi.DualReductions', 0, 'gurobi.TuneTimeLimit', 0, 'debug', 1);
%% ================== MPC滚动优化 ==================
for k = 1:T

    fprintf('MPC滚动优化：第 %d / %d 个15min时段\n', k, T);

    % 当前预测窗口长度
    Np = min(Np_set, T-k+1);
    idx = k:k+Np-1;

    % 当前预测窗口数据
    totalLoad_win = totalLoad_kW(idx);
    WT_pre_win = WT_pre_kW(:, idx);
    PV_pre_win = PV_pre_kW(:, idx);
    Tout_win = Tout_C(idx);

    % 每次滚动重新定义YALMIP变量，避免变量堆积
    yalmip('clear');
    %% ================== 决策变量 ==================
    P_wt = sdpvar(2, Np);
    P_pv = sdpvar(2, Np);

    P_dg = sdpvar(2, Np);

    P_ch = sdpvar(2, Np);
    P_dis = sdpvar(2, Np);
    E_bess = sdpvar(2, Np+1);

    u_ch = binvar(2, Np);
    u_dis = binvar(2, Np);

    Pel = sdpvar(2, Np);
    Pfc = sdpvar(2, Np);
    H = sdpvar(2, Np+1);

    u_el = binvar(2, Np);
    u_fc = binvar(2, Np);

    P_EB = sdpvar(1, Np);
    Tin = sdpvar(1, Np+1);

    %% ================== 约束条件 ==================
    Cons = [];

    % 风光出力约束，必须用(:)强制逐元素约束
    Cons = [Cons, 0 <= P_wt(:) <= WT_pre_win(:)];
    Cons = [Cons, 0 <= P_pv(:) <= PV_pre_win(:)];

    % 柴发约束
    Cons = [Cons, DG_Pmin_kW <= P_dg(:) <= DG_Pmax_kW];

    % 电储充放电约束
    Cons = [Cons, 0 <= P_ch(:) <= BESS_Pch_max_kW * u_ch(:)];
    Cons = [Cons, 0 <= P_dis(:) <= BESS_Pdis_max_kW * u_dis(:)];
    Cons = [Cons, u_ch(:) + u_dis(:) <= 1];

    % 电储容量约束
    Cons = [Cons, BESS_Emin_kWh <= E_bess(:) <= BESS_Emax_kWh];
    Cons = [Cons, E_bess(:,1) == E_bess_now];

    for t = 1:Np
        Cons = [Cons, E_bess(:,t+1) == E_bess(:,t) + eta_ch * P_ch(:,t) * dt_h - (1/eta_dis) * P_dis(:,t) * dt_h];
    end

    % 氢系统约束
    Cons = [Cons, 0 <= Pel(:) <= Pel_max_kW * u_el(:)];
    Cons = [Cons, 0 <= Pfc(:) <= Pfc_max_kW * u_fc(:)];
    Cons = [Cons, u_el(:) + u_fc(:) <= 1];

    % 储氢容量约束
    Cons = [Cons, Hmin_kWh <= H(:) <= Hmax_kWh];
    Cons = [Cons, H(:,1) == H_now];

    for t = 1:Np
        Cons = [Cons, H(:,t+1) == H(:,t) + eta_el * Pel(:,t) * dt_h - (1/eta_fc) * Pfc(:,t) * dt_h];
    end

    % 电锅炉约束
    Cons = [Cons, 0 <= P_EB(:) <= EB_Pmax_kW];

    % 室内温度约束
    Q_heat = eta_EB * P_EB + eta_DG * sum(P_dg, 1);

    Cons = [Cons, Tin(1) == Tin_now];

    for t = 1:Np
        Cons = [Cons, Tin(t+1) == a_T * Tin(t) + (1-a_T) * Tout_win(t) + b_T * Q_heat(t)];

        Cons = [Cons, Tin(t) >= Tmin_C];
        Cons = [Cons, Tin(t) <= Tmax_C];
    end

    Cons = [Cons, Tin(Np+1) >= Tmin_C];
    Cons = [Cons, Tin(Np+1) <= Tmax_C];

    % 系统功率平衡
    Cons = [Cons, totalLoad_win + P_EB - sum(P_dg,1) - sum(P_pv,1) - sum(P_wt,1) - sum(P_dis,1)  + sum(P_ch,1) - sum(Pfc,1) + sum(Pel,1) == 0];
    %% ================== 目标函数 ==================
    Obj_dg = 50 * sum(P_dg(:));

    Obj_bess = 1.2 * sum(P_dis(:)) + 1.0 * sum(P_ch(:));

    Obj_h2 = 1.8 * sum(Pfc(:)) + 1.5 * sum(Pel(:));

    Obj_dump_wt = 50 * sum(WT_pre_win(1,:) - P_wt(1,:) + WT_pre_win(2,:) - P_wt(2,:));

    Obj_dump_pv = 3 * sum(PV_pre_win(1,:) - P_pv(1,:) + PV_pre_win(2,:) - P_pv(2,:));

    Obj_EB = 45 * sum(P_EB(:));

    Objective = Obj_dg + Obj_bess + Obj_h2 + Obj_dump_wt + Obj_dump_pv + Obj_EB;
    %% ================== 求解 ==================
    sol = optimize(Cons, Objective, opt);

    if sol.problem ~= 0
        fprintf('第 %d 个时段MPC求解失败！\n', k);
        disp(sol.info);
        solve_flag(k) = sol.problem;
        break;
    else
        solve_flag(k) = 0;
    end
    %% ================== 只执行第一个15min结果 ==================
    P_dg_act(:,k) = double(P_dg(:,1));
    P_wt_act(:,k) = double(P_wt(:,1));
    P_pv_act(:,k) = double(P_pv(:,1));

    P_ch_act(:,k) = double(P_ch(:,1));
    P_dis_act(:,k) = double(P_dis(:,1));

    Pel_act(:,k) = double(Pel(:,1));
    Pfc_act(:,k) = double(Pfc(:,1));

    P_EB_act(k) = double(P_EB(1));

    % 更新状态：取第一个15min结束后的状态
    E_bess_now = double(E_bess(:,2));
    H_now = double(H(:,2));
    Tin_now = double(Tin(2));

    E_bess_act(:,k+1) = E_bess_now;
    H_act(:,k+1) = H_now;
    Tin_act(k+1) = Tin_now;

    Obj_act(k) = double(Objective);
end
%% ================== 判断是否完整完成 ==================
fail_idx = find(solve_flag ~= 0, 1);
if isempty(fail_idx)
    disp('MPC滚动优化完成。');
    last_k = T;
else
    fprintf('MPC在第 %d 个时段中断。\n', fail_idx);
    last_k = fail_idx - 1;
end
%% ================== 结果整理 ==================
if last_k >= 1
    time_index = (1:last_k)';
    result_P_dg = P_dg_act(1,1:last_k) + P_dg_act(2,1:last_k);
    result_bess = E_bess_act(1,2:last_k+1) + E_bess_act(2,2:last_k+1);
    result_hess = H_act(1,2:last_k+1) + H_act(2,2:last_k+1);
    result = [result_bess; result_hess; result_P_dg]';
    result1 = [E_bess_act(1,2:last_k+1); E_bess_act(2,2:last_k+1); H_act(1,2:last_k+1);  H_act(2,2:last_k+1)]';
else
    disp('第1个时段即求解失败，没有可整理的调度结果');
end