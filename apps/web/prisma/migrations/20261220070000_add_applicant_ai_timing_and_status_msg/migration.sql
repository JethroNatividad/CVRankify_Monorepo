-- AlterTable
ALTER TABLE `Applicant` ADD COLUMN `parsingTimeMsAI` INTEGER NULL,
    ADD COLUMN `scoringTimeMsAI` INTEGER NULL,
    ADD COLUMN `statusAIMsg` TEXT NULL;
